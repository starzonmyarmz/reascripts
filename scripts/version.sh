read_version() {
  {
    git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null | sed 's/^v//' || true
    git ls-files -z --cached --others --exclude-standard -- ':(glob)*/*.lua' ':(exclude)tests' ':(exclude)tools' | xargs -0 sed -n 's/^-- @version //p'
    echo 0.0.0
  } | sort -V | tail -1
}

write_version() {
  :
}
