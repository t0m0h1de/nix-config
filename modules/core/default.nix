{ ... }:
{
  imports = [
    ./common.nix
    ./ca-certs.nix
    ./packages.nix
    ./git.nix
    ./ssh.nix
    ./ai-cli.nix
    ./claude.nix
    ./antigravity.nix
    ./codex.nix
    ./agent-skills.nix
    ./nh.nix
    ./disk-cleanup.nix
  ];
}
