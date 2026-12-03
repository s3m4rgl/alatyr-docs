INSERT INTO issuer_profiles (purpose, backend, vault_mount, vault_role, enabled, created_by, auto_renew_same_key)
VALUES
  ('user_mtls', 'vault', 'pki_user_mtls', 'user-mtls', true, 'deploy/issuers-init', true),
  ('vpn',       'vault', 'pki_vpn',       'vpn',       true, 'deploy/issuers-init', true),
  ('k8s',       'vault', 'pki_k8s',       'k8s',       true, 'deploy/issuers-init', true),
  ('ssh',       'vault_ssh', 'ssh-client-signer', 'ssh-user', true, 'deploy/issuers-init', true)
ON CONFLICT (purpose) DO NOTHING;
