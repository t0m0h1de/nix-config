{ lib, pkgs, ... }:
let
  # Ctrl+h/j/k/l で、Rex・herdr・tmux のペインと Neovim の split をまたいで移動する。
  # 入れ子(Rex ⊃ herdr / tmux ⊃ nvim)のどの層でも、キーはまず一番内側が受け取る:
  #   - Rex: 前で nvim / herdr / tmux などが動いていればキーを中へ渡す(rex-keys.lua、rex.nix で読み込む)
  #   - herdr: vim-herdr-navigation(herdr.nix)。nvim なら中へ渡し、そうでなければ herdr のペインを動かす
  #   - tmux: vim-tmux-navigator 式の bind(下の extraConfig)
  #   - nvim: split を動かす(editors/nvim/plugins.nix)
  # 各層は自分の端まで来たら pane-nav を呼び、pane-nav が外側の層を 1 つずつ試す。
  paneNav = pkgs.callPackage ./package.nix { };
in
{
  home.packages = [ paneNav ];

  # tmux: dotfiles/tmux.conf の vim-tmux-navigator の bind を、端では pane-nav に渡すものに置き換える
  # (後から bind した方が勝つ)。
  programs.tmux.extraConfig = lib.mkAfter ''

    # pane-nav: tmux のペインの端では、外側(herdr / Rex)のペインへ移る。
    bind-key -n 'C-h' if-shell "$is_vim" 'send-keys C-h' "if -F '#{pane_at_left}' 'run-shell -b \"${paneNav}/bin/pane-nav left --from tmux\"' 'select-pane -L'"
    bind-key -n 'C-j' if-shell "$is_vim" 'send-keys C-j' "if -F '#{pane_at_bottom}' 'run-shell -b \"${paneNav}/bin/pane-nav down --from tmux\"' 'select-pane -D'"
    bind-key -n 'C-k' if-shell "$is_vim" 'send-keys C-k' "if -F '#{pane_at_top}' 'run-shell -b \"${paneNav}/bin/pane-nav up --from tmux\"' 'select-pane -U'"
    bind-key -n 'C-l' if-shell "$is_vim" 'send-keys C-l' "if -F '#{pane_at_right}' 'run-shell -b \"${paneNav}/bin/pane-nav right --from tmux\"' 'select-pane -R'"
  '';
}
