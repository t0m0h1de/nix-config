{ lib, ... }:
let
  # AI CLI は自己更新するので Nix では入れず、npx で最新の npm 版を起動する(CLAUDE.md の約束事)。
  # zsh の alias にしないのは、.zshrc を読まない起動(エージェントが Bash や `rex new -- claude` で呼ぶ、
  # スクリプトから呼ぶ)からも同じ版を使うため。alias だとそこでは見えず、claude ではネイティブ
  # インストーラが ~/.local/bin に残した古い版が代わりに動いていた。
  #
  # 名前 → npm のパッケージ。unset は外す環境変数、env は足す環境変数(どちらも ~/.secrets を読んだ後)。
  # claude の unset は、このプロセスだけ CA の上書きを外すもの: Claude Code(npm 版も中身は Bun 製の
  # ネイティブバイナリ)は NODE_OPTIONS=--use-openssl-ca と SSL_CERT_FILE の組み合わせで証明書の検証に
  # 失敗するため(2.1.303 以降は同梱の CA ストアが修正済み)。
  claudeUnset = [ "NODE_OPTIONS" "SSL_CERT_FILE" ];
  claudeConfigDirs = import ./claude-config-dirs.nix;
  clis = {
    claude = { package = "@anthropic-ai/claude-code"; unset = claudeUnset; };
    # Team プランのアカウント用。設定・ログイン情報を ~/.claude-team に分ける(claude-config-dirs.nix)。~/.secrets の
    # CLAUDE_CODE_OAUTH_TOKEN は個人のアカウントのトークンで、ログイン情報より優先されるので外す。
    claude-team = {
      package = "@anthropic-ai/claude-code";
      unset = claudeUnset ++ [ "CLAUDE_CODE_OAUTH_TOKEN" ];
      env.CLAUDE_CONFIG_DIR = "$HOME/${claudeConfigDirs.claude-team}";
    };
    codex = { package = "@openai/codex"; };
    gemini-cli = { package = "@google/gemini-cli"; };
    copilot = { package = "@github/copilot"; };
    jules = { package = "@google/jules"; };
    # npm 12 では、実行ファイルを配置する postinstall に明示的な許可が必要。
    opencode = { package = "@opencode/cli"; allowScripts = true; };
  };

  # ~/.secrets は .zshrc しか読まないので、ラッパーでも読む。読まないと、.zshrc を通らない起動では
  # .npmrc のレジストリのトークン(TAKUMI_GUARD_API_KEY)が空になり、npx が 401 で失敗する。
  # ~/.local/bin は PATH にあり、npm の prefix でもある(modules/dev/langs.nix)。force は、ネイティブ
  # インストーラが置いたシンボリックリンクなど、既存のファイルを置き換えるため。
  wrapper = name: c: lib.nameValuePair ".local/bin/${name}" {
    force = true;
    executable = true;
    text = ''
      #!/usr/bin/env bash
      if [ -f "$HOME/.secrets" ]; then
        . "$HOME/.secrets"
      fi
      ${lib.concatStrings (lib.mapAttrsToList (k: v: "export ${k}=\"${v}\"\n") (c.env or { }))}exec ${lib.optionalString ((c.unset or [ ]) != [ ]) "env ${lib.concatMapStringsSep " " (v: "-u ${v}") c.unset} "}npx ${lib.optionalString (c.allowScripts or false) "--allow-scripts=${c.package} "}${c.package} "$@"
    '';
  };
in
{
  home.file = lib.mapAttrs' wrapper clis;
}
