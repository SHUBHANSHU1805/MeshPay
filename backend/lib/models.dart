class UserRecord {
  final String id;
  final String name;
  final String upiId;
  final String? phone;
  List<int> pinSalt;
  List<int> pinHash;
  int balancePaise;
  final List<String> publicKeysB64;

  UserRecord({
    required this.id,
    required this.name,
    required this.upiId,
    this.phone,
    required this.pinSalt,
    required this.pinHash,
    required this.balancePaise,
    List<String>? publicKeysB64,
  }) : publicKeysB64 = publicKeysB64 ?? [];

  Map<String, dynamic> toPublicJson() => {
        'id': id,
        'name': name,
        'upiId': upiId,
        'balancePaise': balancePaise,
        'balanceRupees': balancePaise / 100.0,
        'hasDeviceKey': publicKeysB64.isNotEmpty,
      };
}

class ApiTxn {
  final String txId;
  final String senderId;
  final String senderUpi;
  final String recipientId;
  final String recipientUpi;
  final int amountPaise;
  final String memo;
  final String channel; // 'DIRECT' | 'MESH'
  final String status; // 'SUCCESS' | 'FAILED'
  final String reason;
  final DateTime createdAt;

  ApiTxn({
    required this.txId,
    required this.senderId,
    required this.senderUpi,
    required this.recipientId,
    required this.recipientUpi,
    required this.amountPaise,
    required this.memo,
    required this.channel,
    required this.status,
    required this.reason,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'txId': txId,
        'senderUpi': senderUpi,
        'recipientUpi': recipientUpi,
        'amountPaise': amountPaise,
        'amountRupees': amountPaise / 100.0,
        'memo': memo,
        'channel': channel,
        'status': status,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
      };
}

class SettlementResult {
  final int statusCode;
  final String message;
  final ApiTxn? txn;

  const SettlementResult(this.statusCode, this.message, {this.txn});

  Map<String, dynamic> toJson() => {
        'code': statusCode,
        'message': message,
        if (txn != null) 'transaction': txn!.toJson(),
      };
}
