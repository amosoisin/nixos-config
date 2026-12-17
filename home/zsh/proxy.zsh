# ===== proxy（会社PCのみ） =====
# /etc/nixos-local/proxy.env があれば読み込み、中の変数をすべて export する。
# このファイルは nix-daemon も読む（network.nix）。root 所有・root:users 0640 で置き、
# ユーザーは読めるが書き換えられないようにする（自宅PCでは存在せず何もしない）。
# パスを変えるときは network.nix の proxyEnvFile も合わせること。
# 詳細はリポジトリの local/README.md を参照。
if [[ -r /etc/nixos-local/proxy.env ]]; then
    set -a
    source /etc/nixos-local/proxy.env
    set +a
fi
