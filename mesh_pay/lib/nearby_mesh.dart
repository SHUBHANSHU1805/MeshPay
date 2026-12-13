import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

/// Offline P2P transport over Google Nearby Connections (BLE + Bluetooth + Wi-Fi Direct).
/// Automatically advertises and discovers nearby MeshPay devices using P2P_CLUSTER,
/// auto-accepts connections, and exchanges JSON payloads.
class NearbyMeshService {
  static const String serviceId = 'com.example.mesh_pay.mesh';

  final Nearby _nearby = Nearby();
  final Map<String, String> connectedPeers = {};
  final Set<String> _connecting = {};
  final Set<String> _discovered = {};

  bool isRunning = false;
  bool hasPermissions = false;
  String? lastError;
  String _nickName = 'MeshPay';

  void Function(String msg)? onLog;
  void Function()? onStateChanged;
  void Function(String endpointId, String peerName)? onPeerConnected;
  void Function(String endpointId, Map<String, dynamic> payload)? onJsonReceived;

  bool get isSupportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> checkPermissions() async {
    if (!isSupportedPlatform) {
      hasPermissions = false;
      return false;
    }
    try {
      final loc = await Permission.locationWhenInUse.isGranted;
      final scan = await Permission.bluetoothScan.isGranted;
      final adv = await Permission.bluetoothAdvertise.isGranted;
      final conn = await Permission.bluetoothConnect.isGranted;
      // On Android <= 11, bluetoothScan/Advertise/Connect report granted; on 12+ all are required.
      hasPermissions = loc && scan && adv && conn;
      onStateChanged?.call();
      return hasPermissions;
    } catch (_) {
      hasPermissions = false;
      return false;
    }
  }

  Future<bool> requestPermissions() async {
    if (!isSupportedPlatform) return false;
    try {
      final statuses = await [
        Permission.locationWhenInUse,
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
        Permission.nearbyWifiDevices,
      ].request();

      final loc = statuses[Permission.locationWhenInUse]?.isGranted ?? false;
      final scan = statuses[Permission.bluetoothScan]?.isGranted ?? false;
      final adv = statuses[Permission.bluetoothAdvertise]?.isGranted ?? false;
      final conn = statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      hasPermissions = loc && scan && adv && conn;
      lastError = hasPermissions ? null : 'Bluetooth & Location permissions are required for offline mesh.';
      onStateChanged?.call();
      return hasPermissions;
    } catch (e) {
      lastError = e.toString();
      onStateChanged?.call();
      return false;
    }
  }

  Future<bool> start(String nickName) async {
    if (!isSupportedPlatform) return false;
    if (!await checkPermissions()) return false;
    if (isRunning && _nickName == nickName) return true;

    await stop();
    _nickName = nickName;
    lastError = null;

    try {
      final adOk = await _nearby.startAdvertising(
        nickName,
        Strategy.P2P_CLUSTER,
        serviceId: serviceId,
        onConnectionInitiated: _handleConnectionInitiated,
        onConnectionResult: (id, status) => _handleConnectionResult(id, status, 'ad'),
        onDisconnected: _handleDisconnected,
      );

      final disOk = await _nearby.startDiscovery(
        nickName,
        Strategy.P2P_CLUSTER,
        serviceId: serviceId,
        onEndpointFound: _handleEndpointFound,
        onEndpointLost: (id) {
          if (id != null) _discovered.remove(id);
        },
      );

      isRunning = adOk || disOk;
      onLog?.call('Nearby mesh radio started as $nickName');
      onStateChanged?.call();
      return isRunning;
    } catch (e) {
      lastError = e.toString();
      isRunning = false;
      onLog?.call('Nearby start error: $e');
      onStateChanged?.call();
      return false;
    }
  }

  Future<void> stop() async {
    if (!isSupportedPlatform) return;
    try {
      await _nearby.stopAdvertising();
      await _nearby.stopDiscovery();
      await _nearby.stopAllEndpoints();
    } catch (_) {}
    isRunning = false;
    connectedPeers.clear();
    _connecting.clear();
    _discovered.clear();
    onStateChanged?.call();
  }

  void _handleEndpointFound(String id, String name, String foundServiceId) {
    if (connectedPeers.containsKey(id) || _connecting.contains(id)) return;
    if (connectedPeers.values.contains(name)) return;
    _discovered.add(id);
    onLog?.call('Discovered peer: $name');

    // Lexicographical tie-breaker avoids simultaneous requestConnection glare.
    final delayMs = _nickName.compareTo(name) <= 0 ? 100 : 1800;
    Future.delayed(Duration(milliseconds: delayMs), () async {
      if (!isRunning || connectedPeers.containsKey(id) || _connecting.contains(id)) return;
      if (!_discovered.contains(id)) return;
      _connecting.add(id);
      try {
        await _nearby.requestConnection(
          _nickName,
          id,
          onConnectionInitiated: (epId, info) => _handleConnectionInitiated(epId, info),
          onConnectionResult: (epId, status) => _handleConnectionResult(epId, status, 'dis'),
          onDisconnected: _handleDisconnected,
        );
      } catch (e) {
        _connecting.remove(id);
        onLog?.call('Connect request error ($name): $e');
      }
    });
  }

  final Map<String, String> _pendingNames = {};

  Future<void> _handleConnectionInitiated(String id, ConnectionInfo info) async {
    _pendingNames[id] = info.endpointName;
    try {
      await _nearby.acceptConnection(
        id,
        onPayLoadRecieved: (epId, payload) {
          if (payload.type == PayloadType.BYTES && payload.bytes != null) {
            try {
              final text = utf8.decode(payload.bytes!);
              final decoded = jsonDecode(text);
              if (decoded is Map<String, dynamic>) {
                onJsonReceived?.call(epId, decoded);
              }
            } catch (e) {
              onLog?.call('Malformed payload from $epId: $e');
            }
          }
        },
      );
    } catch (e) {
      _connecting.remove(id);
      onLog?.call('Accept error: $e');
    }
  }

  void _handleConnectionResult(String id, Status status, String via) {
    _connecting.remove(id);
    final name = _pendingNames.remove(id) ?? id;
    if (status == Status.CONNECTED) {
      connectedPeers[id] = name;
      onLog?.call('Connected to $name ($via)');
      onStateChanged?.call();
      onPeerConnected?.call(id, name);
    } else {
      onLog?.call('Connection $status with $name');
      onStateChanged?.call();
    }
  }

  void _handleDisconnected(String id) {
    final name = connectedPeers.remove(id) ?? id;
    _connecting.remove(id);
    onLog?.call('Disconnected: $name');
    onStateChanged?.call();
  }

  Future<void> sendJson(String endpointId, Map<String, dynamic> data) async {
    if (!isSupportedPlatform || !connectedPeers.containsKey(endpointId)) return;
    try {
      final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
      await _nearby.sendBytesPayload(endpointId, bytes);
    } catch (e) {
      onLog?.call('Send failed to $endpointId: $e');
    }
  }

  Future<void> broadcastJson(Map<String, dynamic> data, {String? excludeEndpointId}) async {
    if (!isSupportedPlatform || connectedPeers.isEmpty) return;
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    for (final epId in List.of(connectedPeers.keys)) {
      if (epId == excludeEndpointId) continue;
      try {
        await _nearby.sendBytesPayload(epId, bytes);
      } catch (e) {
        onLog?.call('Broadcast error to $epId: $e');
      }
    }
  }
}
