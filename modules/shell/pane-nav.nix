{ ... }:
{
  # pane-nav(github:t0m0h1de/pane-nav): Ctrl+h/j/k/l で、Neovim の split と herdr・tmux・Rex の
  # ペインを、入れ子でもまたいで移動する。モジュールは flake.nix で読み込む。
  # tmux(programs.tmux.extraConfig)と Rex(programs.rex.config)へのキーの追加は、それぞれが
  # 有効なら自動で入る。herdr はプラグインの登録だけをモジュールに任せ、キーは herdr.nix で割り当てる。
  # Neovim 側は editors/nvim/plugins.nix。
  programs.pane-nav = {
    enable = true;
    herdr.enable = true;
  };
}
