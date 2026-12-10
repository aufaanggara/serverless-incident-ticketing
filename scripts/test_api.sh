#!/usr/bin/env bash
# Uji CRUD + validasi. Butuh ~/url.txt (dibuat deploy_all.sh) dan Function URL auth NONE.
U=$(cat ~/url.txt)
H='Content-Type: application/json'
echo "== POST";   R=$(curl -s -X POST "${U}incidents" -H "$H" -d '{"title":"Login mencurigakan","severity":"high","reported_by":"falah"}'); echo "$R"
ID=$(echo "$R" | jq -r .incident_id)
echo "== GET list"; curl -s "${U}incidents" | cut -c1-200; echo
echo "== GET one";  curl -s "${U}incidents/$ID"; echo
echo "== PUT";      curl -s -X PUT "${U}incidents/$ID" -H "$H" -d '{"status":"investigating"}'; echo
echo "== DELETE";   curl -s -X DELETE "${U}incidents/$ID"; echo
echo "== GET setelah delete"; curl -s -w " HTTP %{http_code}\n" "${U}incidents/$ID"
t(){ echo "== $1"; curl -s -w " HTTP %{http_code}\n" -X "$2" "${U}$3" -H "$H" -d "$4"; }
t "severity invalid" POST incidents '{"title":"x","severity":"super"}'
t "field asing"      POST incidents '{"title":"x","admin":true}'
t "title kosong"     POST incidents '{"severity":"low"}'
t "JSON rusak"       POST incidents '{rusak'
t "ID bukan UUID"    GET  incidents/abc ''
