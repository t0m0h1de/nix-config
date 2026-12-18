{ lib, ... }:
let
  # AI CLI は自己更新するので Nix では入れず、npx で最新の npm 版を起動する(CLAUDE.md の約束事)。
  # zsh の alias にしないのは、.zshrc を読まない起動(エージェントが Bash や `rex new -- claude` で呼ぶ、
  # スクリプトから呼ぶ)からも同じ版を使うため。alias だとそこでは見えず、claude ではネイティブ
  # インストーラが ~/.local/bin に残した古い版が代わりに動いていた。
  #
  # 名前 → npm のパッケージ。unsetCa は、このプロセスだけ CA の上書きを外すもの:
  # Claude Code(npm 版も中身は Bun 製のネイティブバイナリ)は NODE_OPTIONS=--use-openssl-ca と
  # SSL_CERT_FILE の組み合わせで証明書の検証に失敗するため(2.1.303 以降は同梱の CA ストアが修正済み)。
  clis = {
    claude = { package = "@anthropic-ai/claude-code"; unsetCa = true; };
    codex = { package = "@openai/codex"; };
    gemini-cli = { package = "@google/gemini-cli"; };
    copilot = { package = "@github/copilot"; };
    jules = { package = "@google/jules"; };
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
      exec ${lib.optionalString (c.unsetCa or false) "env -u NODE_OPTIONS -u SSL_CERT_FILE "}npx ${c.package} "$@"
    '';
  };
in
{
  home.file = lib.mapAttrs' wrapper clis;
}
