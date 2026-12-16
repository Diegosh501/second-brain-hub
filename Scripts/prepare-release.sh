#!/bin/bash
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."

usage() {
    cat <<'HELP'
Uso: Scripts/prepare-release.sh [--local-test|--notarize|--check-only] [--output CARTELLA]
  --local-test   Build, test, archivio sorgente e ZIP Mac esclusivamente locale (predefinito).
  --notarize     Come sopra, ma firma una copia e attende la notarizzazione Apple.
  --check-only   Esegue i controlli e compila senza creare un kit.
  --output       Cartella base dei kit (predefinita: build/handoff).
Nessuna modalità pubblica su GitHub o modifica la copia installata.
HELP
}
mode=--local-test
mode_set=0
output="build/handoff"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --local-test|--notarize|--check-only)
            [[ "$mode_set" == 0 ]] || { usage >&2; exit 64; }
            mode="$1"; mode_set=1; shift ;;
        --output)
            [[ $# -ge 2 && -n "$2" && "$2" != --* ]] || { usage >&2; exit 64; }
            output="$2"; shift 2 ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 64 ;;
    esac
done
if [[ "$mode" == --notarize ]]; then
    [[ ${HUB_DEVELOPER_ID:-} == "Developer ID Application: "* && -n ${HUB_NOTARY_PROFILE:-} ]] ||
        { echo "Prima configura Developer ID Application e profilo notarytool. Vedi RILASCIO.md." >&2; exit 78; }
    security find-identity -v -p codesigning | grep -Fq "\"$HUB_DEVELOPER_ID\"" ||
        { echo "Il certificato indicato non è disponibile nel Portachiavi." >&2; exit 78; }
    [[ "$(uname -m)" == arm64 ]] ||
        { echo "Per il pacchetto pubblico corrente serve una build Apple Silicon." >&2; exit 78; }
fi

work="$(mktemp -d)"
trap '/bin/rm -rf "$work"' EXIT
start="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
/bin/bash -n build.sh Scripts/package-release.sh Scripts/prepare-release.sh 'Prepara rilascio.command' Tests/run.sh
echo "== Test Mac =="
./Tests/run.sh

/usr/bin/python3 -m json.tool Docs/plugin-v1.schema.json >/dev/null
/usr/bin/python3 -m json.tool Examples/Plugins/documentazione.json >/dev/null
phone_result="Server QR, associazione, approvazione, isolamento e revoca verificati via loopback. Safari su iPhone fisico da provare."

echo "== Build Mac =="
if [[ "$mode" == --check-only ]]; then
    ./build.sh
    codesign --verify --deep --strict 'build/Second Brain Hub.app'
    printf 'Controlli completati. %s\n' "$phone_result"
    exit 0
fi
Scripts/package-release.sh "$mode"
app='build/Second Brain Hub.app'
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
architecture="$(uname -m)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
basename="Second-Brain-Hub-$version-$architecture"
[[ "$mode" == --notarize ]] || basename="$basename-SOLO-TEST-LOCALE"

mkdir -p "$output"
output="$(cd "$output" && pwd -P)"
final="$output/$version-$(date -u '+%Y%m%d-%H%M%SZ')"
[[ ! -e "$final" ]] || { echo "Kit già presente: $final" >&2; exit 73; }
kit="$work/kit"
repo="$work/second-brain-hub"
mkdir "$kit" "$repo"
while IFS= read -r entry || [[ -n "$entry" ]]; do
    [[ -z "$entry" || "$entry" == '#'* ]] && continue
    [[ "$entry" != /* && "$entry" != *..* && -f "$entry" && ! -L "$entry" ]] ||
        { echo "Percorso manifesto non valido: $entry" >&2; exit 65; }
    dir="$(dirname "$entry")"
    # Also reject a linked ancestor, not just linked files.
    [[ "$(cd "$dir" && pwd -P)" == "$(pwd -P)${dir:+/${dir}}" || "$dir" == "." && "$(cd "$dir" && pwd -P)" == "$(pwd -P)" ]] ||
        { echo "Cartella sorgente non locale al checkout: $dir" >&2; exit 65; }
    mkdir -p "$repo/$dir"
    cp -p "$entry" "$repo/$entry"
done < Scripts/source-manifest.txt

sourcezip="Second-Brain-Hub-$version-open-source-Mac-QR.zip"
ditto -c -k --norsrc --keepParent "$repo" "$kit/$sourcezip"
cp "build/release/$basename.zip" "build/release/$basename.zip.sha256" "$kit/"
(
    cd "$kit"
    shasum -a 256 "$sourcezip" > "$sourcezip.sha256"
    shasum -a 256 -c "$basename.zip.sha256"
    shasum -a 256 -c "$sourcezip.sha256"
    unzip -tq "$basename.zip"
    unzip -tq "$sourcezip"
    unzip -Z1 "$sourcezip" > "$work/source-entries"
    if grep -Eq '(^|/)(Backups|build|previous|\.git)(/|$)|(^|/)(hub\.json|\.env[^/]*)$|\.(p12|mobileprovision)$' "$work/source-entries"; then
        echo 'Pacchetto sorgente bloccato: contiene un percorso riservato.' >&2; exit 65
    fi
    grep -Fxq 'second-brain-hub/.github/workflows/collaudo.yml' "$work/source-entries"
    grep -Fxq 'second-brain-hub/LICENSE' "$work/source-entries"
)
ditto -x -k "$kit/$basename.zip" "$work/mac-verifica"
codesign --verify --deep --strict "$work/mac-verifica/Second Brain Hub.app"
mac_result="Firma locale, non notarizzato. Non distribuire questo ZIP."
if [[ "$mode" == --notarize ]]; then
    xcrun stapler validate "$work/mac-verifica/Second Brain Hub.app"
    spctl --assess --type execute --verbose "$work/mac-verifica/Second Brain Hub.app"
    mac_result="Firma Developer ID, ticket e valutazione Gatekeeper verificati sulla copia dello ZIP. Test su un secondo Mac ancora necessario."
fi

cp GITHUB.md RILASCIO.md AUTOMAZIONE.md "$kit/"
cp Docs/TELEFONO-QR.md Docs/CONNESSIONI.md "$kit/"
cp Examples/Plugins/documentazione.json "$kit/Plugin-esempio.json"
cp Examples/Skills/revisione-note/SKILL.md "$kit/SKILL.md"
cat > "$kit/COLLAUDO.md" <<REPORT
# Collaudo Second Brain Hub $version
- Avvio: $start (UTC)
- Mac: test automatici, build $architecture e verifica della firma dello ZIP superati.
- Distribuzione Mac: $mac_result
- Telefono via QR: $phone_result
- Sorgente: lista esplicita, checksum degli ZIP e integrità verificati; archivio e preferenze locali non inclusi.
- GitHub: workflow di test incluso, non eseguito da questo comando. Nessun repository o release creati.
- Installazione: il comando non modifica l’app già installata.
REPORT
cat > "$kit/BOZZA-RELEASE.md" <<NOTES
# Second Brain Hub v$version
Hub locale per Mac con Centro Hub, progetti, assistente locale, Connessioni, QR telefono e pannello Spazio e AI. Sorgente MIT, plugin JSON e skill Markdown con import esplicito, senza script.

- Mac Apple Silicon, macOS 14 o successivo. Ollama e modelli non inclusi. Apple Intelligence è facoltativa sui Mac supportati.
- Telefono: anteprima in sola lettura via QR sulla stessa rete privata, nessuna app da installare e nessuna sincronizzazione.
- Il sorgente può essere pubblicato separatamente. Allegare come binario pubblico esclusivamente il pacchetto notarizzato dopo prova su un secondo Mac.
NOTES
mv "$kit" "$final"
printf '\nKit pronto: %s\n%s\n' "$final" "$phone_result"
