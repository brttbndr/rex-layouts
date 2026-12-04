# Lint, format, type-check, and test tools run in Docker (see Dockerfile).
set positional-arguments := true

image := "rex-layouts-dev"

# List the recipes
default:
    @just --list

# Build the tools image
image:
    docker build --quiet -t {{ image }} . >/dev/null

# Run a command in the tools image
run *args: image
    docker run --rm --platform linux/amd64 -v "$PWD:/src" -w /src {{ image }} "$@"

# Run the specs with Lua 5.1, which Rex uses
test:
    just run busted

# Run the specs with LuaJIT too
test-luajit:
    just run busted --lua=luajit

# Run the specs with coverage and fail below 100% of lines
coverage:
    just run spec/coverage.sh

# Lint the module and the specs
lint:
    just run selene .
    just run sh -c 'cd spec && selene .'

# Check formatting
fmt-check:
    just run stylua --check .

# Format the code
fmt:
    just run stylua .

# Check types with lua-language-server
typecheck:
    just run lua-language-server --check=. --checklevel=Warning --check_format=pretty --logpath=/tmp/luals

# Run every check
check: fmt-check lint typecheck coverage test-luajit

# Test against your running Rex server (needs rex on PATH; runs on the host)
e2e:
    spec/e2e/run.sh
