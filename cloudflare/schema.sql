CREATE TABLE IF NOT EXISTS devices (
  device_id TEXT PRIMARY KEY,
  status_json TEXT NOT NULL DEFAULT '{}',
  updated_at INTEGER NOT NULL DEFAULT 0,
  pending_command TEXT,
  command_id TEXT,
  command_created_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_devices_updated_at ON devices(updated_at);
