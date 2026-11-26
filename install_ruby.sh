export VLC_RUBY_ENV="/Users/andreas/Documents/Codex/2026-11-26/bau/work/ruby-env"
export MAMBA_ROOT_PREFIX="$VLC_RUBY_ENV/mamba-root"
export XDG_CACHE_HOME="$VLC_RUBY_ENV/cache"
export GEM_HOME="$VLC_RUBY_ENV/env"
export GEM_PATH="$VLC_RUBY_ENV/env"
export GEM_SPEC_CACHE="$VLC_RUBY_ENV/gem-specs"
export CP_HOME_DIR="$VLC_RUBY_ENV/cocoapods-home"
export CP_REPOS_DIR="$VLC_RUBY_ENV/cocoapods-repos"
export CP_CACHE_DIR="$VLC_RUBY_ENV/cocoapods-cache"

cd /Users/andreas/Documents/GitHub/vlc-ios.nona00
"$VLC_RUBY_ENV/bin/micromamba" run -p "$VLC_RUBY_ENV/env" pod install
open -a Xcode VLC.xcworkspace
