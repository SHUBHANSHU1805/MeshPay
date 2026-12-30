-- MeshPay Phase 1 Production PostgreSQL Schema
-- Double-entry ledger + Ed25519 device keys + idempotent mesh settlement

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE users (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name            TEXT NOT NULL,
  phone           TEXT UNIQUE,
  upi_id          TEXT NOT NULL UNIQUE,
  pin_salt        BYTEA NOT NULL,
  pin_hash        BYTEA NOT NULL,
  balance_paise   BIGINT NOT NULL DEFAULT 0 CHECK (balance_paise >= 0),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Per-device asymmetric keys (Ed25519 public keys).
-- Private keys stay inside Android Keystore / iOS Keychain and never leave the device.
CREATE TABLE device_keys (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  public_key_b64  TEXT NOT NULL,
  algorithm       TEXT NOT NULL DEFAULT 'Ed25519',
  active          BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_device_keys_user ON device_keys(user_id) WHERE active = TRUE;

-- Idempotency table: claim SHA-256(envelope) BEFORE verifying/settling
-- so duplicate gossip copies from multiple bridges settle at most once.
CREATE TABLE idempotency_keys (
  key_hash        TEXT PRIMARY KEY,
  tx_id           TEXT NOT NULL UNIQUE,
  status_code     INT NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE transactions (
  tx_id           TEXT PRIMARY KEY,
  sender_id       UUID NOT NULL REFERENCES users(id),
  recipient_id    UUID NOT NULL REFERENCES users(id),
  amount_paise    BIGINT NOT NULL CHECK (amount_paise > 0),
  memo            TEXT NOT NULL DEFAULT '',
  channel         TEXT NOT NULL CHECK (channel IN ('DIRECT', 'MESH')),
  status          TEXT NOT NULL CHECK (status IN ('SUCCESS', 'FAILED')),
  reason          TEXT NOT NULL DEFAULT '',
  envelope_hash   TEXT NOT NULL UNIQUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (sender_id <> recipient_id)
);
CREATE INDEX idx_txns_sender ON transactions(sender_id, created_at DESC);
CREATE INDEX idx_txns_recipient ON transactions(recipient_id, created_at DESC);

-- Immutable double-entry ledger (every settled payment creates 1 debit + 1 credit row).
CREATE TABLE ledger_entries (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tx_id           TEXT NOT NULL REFERENCES transactions(tx_id),
  user_id         UUID NOT NULL REFERENCES users(id),
  entry_type      TEXT NOT NULL CHECK (entry_type IN ('DEBIT', 'CREDIT')),
  amount_paise    BIGINT NOT NULL CHECK (amount_paise > 0),
  balance_after   BIGINT NOT NULL CHECK (balance_after >= 0),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_ledger_user ON ledger_entries(user_id, created_at DESC);
