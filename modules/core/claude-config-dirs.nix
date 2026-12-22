# Claude Code の設定ディレクトリ($HOME からの相対パス)。キーはそれを使うコマンド(modules/core/ai-cli.nix)。
# 共有設定(claude.nix)とスキル(agent-skills.nix)は、ここにあるディレクトリすべてに反映する。
# ここに無いディレクトリを CLAUDE_CONFIG_DIR に使うと、権限のルールや hook の無い Claude Code になる。
{
  claude = ".claude";
  claude-team = ".claude-team";
}
