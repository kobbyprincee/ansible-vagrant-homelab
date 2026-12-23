-- Managed by Ansible. Manual edits will be overwritten.
-- Run as the postgres superuser over the local socket; SET ROLE makes appuser
-- the owner of every object created here.
SET ROLE appuser;

CREATE TABLE IF NOT EXISTS guestbook_entries (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 80),
  message text NOT NULL CHECK (char_length(message) BETWEEN 1 AND 1000),
  written_by text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS guestbook_entries_created_at_idx
  ON guestbook_entries (created_at DESC);
