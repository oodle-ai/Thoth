#!/bin/sh -e
export GITHUB_ACTION_REPOSITORY="${GITHUB_ACTION_REPOSITORY:-"$GITHUB_REPOSITORY"}"

ensure_installed() { for item in "$@"; do type "${item%%;*}" 1> /dev/null 2> /dev/null || echo "${item#*;}"; done | sort -u | (type eatmydata 1> /dev/null 2> /dev/null && xargs -r sudo eatmydata apt-get install || xargs -r sudo apt-get install); }
ensure_installed eatmydata jq curl wget "$@"

if ! type otel.sh 2> /dev/null; then
  action_tag_name="$(echo "$GITHUB_ACTION_REF" | cut -sd @ -f 2-)"
  if [ -z "$action_tag_name" ]; then action_tag_name="v$(cat ../../../VERSION)"; fi
  if [ -n "$action_tag_name" ]; then
    debian_file=/var/cache/apt/archives/opentelemetry-shell_$(cat ../../../VERSION)_all.deb
    if ! [ -f "$debian_file" ]; then
      if [ "$GITHUB_REPOSITORY" = "$GITHUB_ACTION_REPOSITORY" ] && [ -f "$GITHUB_WORKSPACE"/package.deb ]; then
        echo "Using local debian." >&2
        sudo mv "$GITHUB_WORKSPACE"/package.deb "$debian_file"
      else
        gh_releases | ( [ "$action_tag_name" = main ] && jq '.[0]' || jq '.[] | select(.tag_name=="'"$action_tag_name"'")' ) | jq -r '.assets[].browser_download_url' | grep '.deb$' | xargs wget -O - | sudo tee "$debian_file" > /dev/null
      fi
    fi
    sudo -E -H eatmydata apt-get -o Binary::apt::APT::Keep-Downloaded-Packages=true install -y "$debian_file"
  else
    false
  fi || (
      echo ::warning::'Cannot find release for specified tag, falling back to latest. This may be due to tags that haven'\''t finished building yet (like in a fresh fork), in which case this will resolve automatically.' >&2
      curl --fail -L -s -H "Authorization: Bearer $INPUT_GITHUB_TOKEN" "${GITHUB_API_URL:-https://api.github.com}"/repos/"$GITHUB_ACTION_REPOSITORY"/releases/latest | jq '.assets[] | select(.name | endswith(".deb")) | .url' -r | xargs -0 -I '{}' wget --header "Authorization: Bearer $INPUT_GITHUB_TOKEN" --header 'Accept: application/octet-stream' -O /tmp/package.deb '{}'
      sudo -E -H eatmydata apt-get install -y /tmp/package.deb
      rm /tmp/package.deb
    ) || (
      # This fork publishes no releases, so every job installs from the
      # root repository. Install a pinned version, not the latest one: the
      # scripts in this fork are older than the root repository, and a new
      # root release can make this step hang until the job times out.
      echo ::warning::'Cannot find any release in repository, falling back to root repository' >&2
      root_version=5.67.0
      root_package=/tmp/opentelemetry-shell.deb
      root_url=https://github.com/plengauer/Thoth/releases/download/v"$root_version"
      wget -O "$root_package" "$root_url"/opentelemetry-shell_"$root_version"_"$(dpkg --print-architecture)".deb \
        || wget -O "$root_package" "$root_url"/opentelemetry-shell_"$root_version"_all.deb
      sudo -E -H eatmydata apt-get install -y "$root_package"
      rm "$root_package"
    )
fi
