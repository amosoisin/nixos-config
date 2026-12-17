# ===== proxy（会社PCのみ） =====
# ~/.config/local/proxy.env があれば読み込み、中の変数をすべて export する。
# ファイルはリポジトリ外にだけ置く（自宅PCでは存在せず何もしない）。
# 詳細はリポジトリの local/README.md を参照。
if [[ -r ~/.config/local/proxy.env ]]; then
    set -a
    source ~/.config/local/proxy.env
    set +a
fi
