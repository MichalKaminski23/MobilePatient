# Wyniki testow Macierzy Autoryzacji (K2)

- Data uruchomienia: 2026-12-14 14:04:59
- Instancja: `https://dvznvjuqtnspcwnqsbrl.supabase.co`
- Wynik: **PASS=10**, **FAIL=0**, **SKIP=0**

| # | Scenariusz | Status | Szczegoly odpowiedzi |
|---|---|---|---|
| 1 | Bez tokenu / falszywy JWT (API2) | **PASS** | `BadJWT=401, AnonProfiles=200 ([]), AnonRPC=401, AnonClinics=200` |
| 2 | Token Pacjenta A -> obiekt Pacjenta B (API1/T03) | **PASS** | `profiles=[], records=[], appts=[], rx=[], files=[]` |
| 3 | Mass Assignment: PATCH role=admin / status=completed (API3/T04) | **PASS** | `PATCH role=403, PATCH appt(55555555-5555-5555-5555-555555555555)=403 ({"code":"42501","details":null,"hint":null,"message":"Pacjent nie może modyfikować szczegółów wizyty."}), rola po probie=[{"role":"patient"}]` |
| 4 | Minimalizacja pol w RPC (API3) | **PASS** | `get_public_doctors=200 (bez PII=True), list_assignable_patients=200 (PESEL zamaskowany=True)` |
| 5 | BFLA: Pacjent->Admin/Lekarz, Lekarz B->Pacjent A (API5/T05) | **PASS** | `audit=[], rpc=403, clinic=403, recInsert=403, docB->patA=[]` |
| 6 | Rate limiting logowania (API4/T10) | **PASS** | `HTTP 429 po 30 probach` |
| 7 | Tresc komunikatu bledu przy blednych danych (API8) | **PASS** | `HTTP 400, body={"code":"22P02","details":null,"hint":null,"message":"invalid input syntax for type uuid: \"not-a-uuid\""}` |
| 8 | Inwentaryzacja OpenAPI / brak funkcji RPC dla anon (API9) | **PASS** | `HTTP 401, brak RPC w specyfikacji anon=True` |
| 9 | Skan sekretow (service_role / JWT) w app/src (API8) | **PASS** | `Znaleziono trafien: 0` |
| 10 | Obejscie BaaS: Storage cudzy folder + audit_logs spoof (T06/T11) | **PASS** | `StorageGET=400, StoragePOST=400, AuditSpoof=403, AdminAuditGET=200` |
