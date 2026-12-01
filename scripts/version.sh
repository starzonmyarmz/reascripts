read_version() {
  {
    git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null | sed 's/^v//'
    grep -rh --include='*.lua' --exclude-dir=tests --exclude-dir=scripts --exclude-dir=lib '^-- @version ' . | sed 's/^-- @version //'
    echo 0.0.0
  } | sort -V | tail -1
}

write_version() {
  :
}
