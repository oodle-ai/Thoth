#!/bin/bash
# Put back the binaries that inject_and_init.sh moved aside. Run this only
# when the setup stops before it is complete: the wrappers at the original
# paths need a running SDK, and without one they can make later steps fail.
relocated_binary_dir="$(pwd)/relocated_bin"
[ -d "$relocated_binary_dir" ] || exit 0

runner_dir="$(readlink -f /proc/*/exe 2> /dev/null | grep '/Runner.Worker$' | head -n 1 | rev | cut -d / -f 4- | rev)"
for relocated_node in "$relocated_binary_dir"/*/node; do
  [ -f "$relocated_node" ] || continue
  node_dir_name="$(basename "$(dirname "$relocated_node")")"
  for node_path in "$runner_dir"/*/externals/"$node_dir_name"/bin/node; do
    [ -d "$(dirname "$node_path")" ] || continue
    rm -f "$node_path"
    cp -p "$relocated_node" "$node_path"
  done
done

if [ -f "$relocated_binary_dir"/docker ]; then
  docker_path="$(which docker || echo /usr/bin/docker)"
  sudo mv -f "$relocated_binary_dir"/docker "$docker_path"
fi
