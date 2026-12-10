#!/usr/bin/env bash
set -euo pipefail
umask 077
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf -- "$test_root"' EXIT
export HOME="$test_root/home with spaces"
mkdir -p "$HOME"
export MOCK_STATE="$test_root/state.json"
export MOCK_TENANT=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa
export MOCK_SUBSCRIPTION=bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb
export MOCK_SANDBOX=cccccccc-cccc-4ccc-8ccc-cccccccccccc
export MOCK_WINDOWS_PREFIX='\\wsl.localhost\MockDistro'
echo '{"group":null,"users":[],"owners":[],"members":[],"rg":null,"roles":[]}' > "$MOCK_STATE"

option() {
    local name=$1
    shift
    while (( $# )); do
        if [[ $1 == "$name" ]]; then echo "$2"; return; fi
        shift
    done
    echo "Missing mock option: $name" >&2
    return 1
}
update() {
    jq "$@" "$MOCK_STATE" > "$MOCK_STATE.tmp"
    mv "$MOCK_STATE.tmp" "$MOCK_STATE"
}
az() {
    if [[ ${1:-} == --version ]]; then
        printf 'Python (%s) 3.14.10\n' "${MOCK_AZ_PLATFORM:-Linux}"
        return
    fi
    case "$1 $2 ${3:-}" in
        "account set "* ) ;;
        "account show "* )
            jq -n --arg tenant "$MOCK_TENANT" --arg subscription "$MOCK_SUBSCRIPTION" \
                '{tenantId:$tenant,id:$subscription,state:"Enabled",user:{type:"user"}}' ;;
        "account list-locations "* ) echo '[{"name":"westus3"}]' ;;
        "ad signed-in-user show" ) echo '{"id":"admin"}' ;;
        "role definition list" ) jq -n --arg id "$MOCK_SANDBOX" '[{id:$id}]' ;;
        "ad group list" ) jq '[.group | select(. != null)]' "$MOCK_STATE" ;;
        "ad user list" )
            local filter upn
            filter=$(option --filter "$@"); upn=${filter#*\'}; upn=${upn%\'}
            jq --arg upn "$upn" '[.users[] | select(.userPrincipalName == $upn)]' "$MOCK_STATE" ;;
        "ad group create" )
            update '.group = {id:"group",securityEnabled:true,mailEnabled:false,isAssignableToRole:false,groupTypes:[]}'
            jq '.group' "$MOCK_STATE" ;;
        "ad group owner" )
            case "$4" in
                list) jq '[.owners[] | {id:.}]' "$MOCK_STATE" ;;
                add) update --arg id "$(option --owner-object-id "$@")" '.owners += [$id]' ;;
                *) return 1 ;;
            esac ;;
        "ad group member" )
            case "$4" in
                list) jq '[.members[] | {id:.}]' "$MOCK_STATE" ;;
                check) jq --arg id "$(option --member-id "$@")" '{value:(.members | index($id) != null)}' "$MOCK_STATE" ;;
                add) update --arg id "$(option --member-id "$@")" '.members += [$id]' ;;
                *) return 1 ;;
            esac ;;
        "group exists "* ) jq '.rg != null' "$MOCK_STATE" ;;
        "group show "* ) jq '.rg' "$MOCK_STATE" ;;
        "group create "* ) update --arg location "$(option --location "$@")" '.rg = {location:$location}'; echo '{}' ;;
        "role assignment list" ) jq '.roles' "$MOCK_STATE" ;;
        "role assignment create" )
            local role
            [[ $(option --scope "$@") == "/subscriptions/$MOCK_SUBSCRIPTION/resourceGroups/hack-rg" ]] || return 1
            [[ $(option --assignee-object-id "$@") == group ]] || return 1
            role=$(option --role "$@")
            update --arg role "$role" --arg scope "$(option --scope "$@")" \
                '.roles += [{roleDefinitionId:$role,scope:$scope,principalId:"group"}]'
            echo '{}' ;;
        "rest "* )
            local method url
            method=$(option --method "$@"); url=$(option --url "$@")
            if [[ $method == get ]]; then
                case "$url" in
                    *"/domains?"*) echo '{"value":[{"id":"hacktest.onmicrosoft.com","isInitial":true,"isVerified":true}]}' ;;
                    *"/groups/"*) jq '.group' "$MOCK_STATE" ;;
                    *"/users/"*)
                        local id=${url%%\?*}
                        jq --arg id "${id##*/}" '.users[] | select(.id == $id)' "$MOCK_STATE" ;;
                    *) return 1 ;;
                esac
            elif [[ $method == post && $url == https://graph.microsoft.com/v1.0/users ]]; then
                local body user number
                body=$(option --body "$@"); body=${body#@}
                if [[ ${MOCK_AZ_PLATFORM:-Linux} == Windows ]]; then
                    [[ $body == "$MOCK_WINDOWS_PREFIX"* ]] || { echo 'Windows Azure CLI received a Linux request-file path.' >&2; return 1; }
                    body=${body#"$MOCK_WINDOWS_PREFIX"}
                    body=${body//\\//}
                fi
                jq -e '.passwordProfile.forceChangePasswordNextSignIn == true and
                    (.passwordProfile.password | length >= 32)' "$body" >/dev/null || return 1
                number=$(jq '.users | length + 1' "$MOCK_STATE")
                user=$(jq --arg id "user-$number" '. + {id:$id,creationType:null} | del(.passwordProfile)' "$body")
                update --argjson user "$user" '.users += [$user]'
                jq -n --arg id "user-$number" '{id:$id}'
            else return 1; fi ;;
        *) echo "Unexpected Azure mock call: $*" >&2; return 1 ;;
    esac
}
wslpath() {
    [[ $1 == -w && ${MOCK_AZ_PLATFORM:-Linux} == Windows ]] ||
        { echo 'Unexpected Windows path conversion for native Linux Azure CLI.' >&2; return 1; }
    printf '%s%s\n' "$MOCK_WINDOWS_PREFIX" "${2//\//\\}"
}
export -f az option update wslpath

run_script() {
    bash "$script_dir/bootstrap-team.sh" "$MOCK_TENANT" "$MOCK_SUBSCRIPTION" westus3 "$@" < /dev/null > "$test_root/output.log" 2>&1 ||
        { cat "$test_root/output.log"; return 1; }
}
run_script
jq -e '(.users | length) == 5 and (.members | unique | length) == 5 and
    (.roles | length) == 2 and .owners == ["admin"]' "$MOCK_STATE" >/dev/null
records=$(find "$HOME/.hackathon-credentials" -mindepth 1 -maxdepth 1 -type d)
for file in "$records"/hack-user*.json; do
    jq -er '.initialPassword' "$file" > "$test_root/password.txt"
    if grep -Fqf "$test_root/password.txt" "$test_root/output.log" "$MOCK_STATE"; then
        echo 'Password leaked into output.' >&2; exit 1
    fi
done
pwsh -NoLogo -NoProfile -Command '
    $root = Join-Path $env:HOME ".hackathon-credentials"
    $paths = @(Get-Item -Force $root) + @(Get-ChildItem -Force -Recurse $root)
    foreach ($path in $paths) {
        $expected = if ($path.PSIsContainer) { 448 } else { 384 }
        if ([int][IO.File]::GetUnixFileMode($path.FullName) -ne $expected) { throw "Incorrect permissions: $path" }
    }'
run_script --reuse-existing
jq -e '(.users | length) == 5 and (.roles | length) == 2' "$MOCK_STATE" >/dev/null
for condition in null '""'; do
    update --argjson condition "$condition" '.roles |= map(. + {condition:$condition})'
    run_script --reuse-existing
done
update '.roles[0].condition = "restricted"'
if run_script --reuse-existing > "$test_root/conditional.log"; then
    echo 'An existing conditional role assignment was accepted.' >&2; exit 1
fi
grep -q 'conditional or ambiguous' "$test_root/output.log"
echo 'PASS: Missing, null, and empty role conditions accepted; nonempty conditions rejected; no subscription prompt.'
echo 'PASS: Bash local-style setup, private credentials, paths with spaces, and reuse without password resets.'
if [[ ${MOCK_AZ_PLATFORM:-Linux} == Windows ]]; then
    echo 'PASS: WSL with Windows Azure CLI uses converted UNC paths for all five JSON request files.'
fi
