# Cubix Platform Engineering – Project X miniplatform

**8. hét: Dinamikus (kérészéletű) környezetek** (tag: `week8-ephemeral-envs`, fő ág: `platformeng-w3`)

A Project X fejlesztői pull requesttel igényelnek környezetet. A GitHub Actions pipeline pull requestre `fmt` + `validate` + `plan` lépést futtat, a fő ágra merge után `apply`-t (először a sandboxra, a többi környezetre jóváhagyással). A kód template-ekből épül: Terraform-modulok (`terraform/modules/`) és a platform Helm chartja ([`charts/aks-baseline`](charts/aks-baseline)).

A 8. héttől **minden pull request saját, kérészéletű környezetet kap**: `pr<a PR száma>`. Ugyanabból a kódból és modulokból épül, mint a stabil környezetek, és a PR commitjának chartját telepíti, így minden változás a merge előtt élő clusteren is kipróbálható.

| Mikor | Mi történik | Workflow |
|---|---|---|
| PR megnyitása, újranyitása, új commit | a `pr<szám>` környezet létrejön / frissül | [`ephemeral-env.yml`](.github/workflows/ephemeral-env.yml) |
| PR lezárása (merge-dzsel vagy anélkül) | a környezet lebomlik, a workspace-e törlődik | [`ephemeral-env.yml`](.github/workflows/ephemeral-env.yml) |
| minden este 20:07 | minden `pr<szám>` környezet lebomlik (a PR következő commitja újra létrehozza) | [`ephemeral-cleanup.yml`](.github/workflows/ephemeral-cleanup.yml) |

Minden futás hozzászól a PR-hez (elindult / elkészült a címekkel / lebontva), így a PR-en végigkövethető a környezet élete.

## Leadott anyagok

| Elvárás | Hol található |
|---|---|
| A Terraform-repó `week8-ephemeral-envs` taggel | ez a repó, tag: `week8-ephemeral-envs` |
| GitHub workflow, ami pull requestre legyárt egy környezetet, és lezáráskor (merge-dzsel vagy anélkül) lebontja | [`.github/workflows/ephemeral-env.yml`](.github/workflows/ephemeral-env.yml) (a közös lebontás: [`.github/actions/ephemeral-destroy`](.github/actions/ephemeral-destroy/action.yml)); a környezet bemenete: [`terraform/environments/ephemeral/pr.tfvars`](terraform/environments/ephemeral/pr.tfvars), [`terraform/ephemeral.tf`](terraform/ephemeral.tf) |
| A környezetek minden este törlődnek | [`.github/workflows/ephemeral-cleanup.yml`](.github/workflows/ephemeral-cleanup.yml) |
| Egy pull request, amin nyomon követhető a folyamat | a beadásban megadott PR: a hozzászólásai és a *Checks* fül futásai |
| Frissített leírás | [`dokumentacio/kornyezetigenyles.md`](dokumentacio/kornyezetigenyles.md) (8.0; a PR-környezetek: 2.5, 3.8, 4.10) |

## Döntések

- **Konvenció a stabil környezetektől való megkülönböztetésre:** a `pr<szám>` név (workspace, erőforrásnevek, DNS) a kérészéletű környezeteké. Az éjszakai takarítás ez alapján választ, ezért a Terraform nem enged stabil környezetet ilyen névvel (és PR-környezetet más névvel) létrehozni. A PR-környezetek közös bemenete egy alkönyvtárban van (`environments/ephemeral/`), így a stabil környezetek listájára nem kerülnek fel; az Azure-ban a `lifecycle = ephemeral` és `pull_request = #<szám>` címke jelöli őket.
- **Ugyanaz a kód, nincs külön plan és jóváhagyás:** a PR-környezet pontosan azt építi, amit a merge után az sbx kapna; a környezet a PR-é, este úgyis eltűnik.
- **Minden este, kivétel nélkül:** a takarítás nem nézi, nyitott-e még a PR. Ez kényszerít: a PR-környezetben semmit nem lehet kézzel összerakni, ami kell, annak a kódban a helye. Ami a lezáráskor valamiért megmaradt, azt is eltünteti.
- **Miért éri meg:** egy hosszú életű környezet ára (a kurzus modelljében havi kb. 1,85 millió Ft) kb. 360 kétórás PR-környezet ára, a várakozás pedig napi 10 emberóránál már többe kerül, mint maga a környezet (leírás: 4.10).
- **Kvóta:** az sbx mellett egyszerre egy PR-környezet fér el (2 + 2 vCPU a 4 vCPU-s DASv5-kvótából).

**A 7. heti visszajelzések alapján:**

- A modulok kimenetei egész objektumok (`module.aks.cluster`, `module.dns.zone`, `module.argocd.release`, `module.aks_baseline.repository` …); a hívó azt használja belőlük, amire szüksége van.
- A modulokon belül témánként külön fájlok (pl. `modules/aks`: `cluster.tf`, `network.tf`, `identity.tf`, `rbac.tf`).
- A lefutott `moved` blokkokat (`migracio.tf`) töröltem; ha újra kell ilyen, oda kerül, ahol az érintett modult hívom.
- A chart sémája a JSON Schema `format` kulcsszavát használja (`uuid`, `email`, `hostname`) a reguláris kifejezések helyett, és nincs benne `definitions` (minden szabály ott van, ahol használom).
- A chartot **helm unittest** esetek ellenőrzik ([`charts/aks-baseline/tests/`](charts/aks-baseline/tests)), a CI-ban ([`aks-baseline-lint.yml`](.github/workflows/aks-baseline-lint.yml)).

## Hetek és tagek

| Hét | Tag | Tartalom |
|---|---|---|
| 3. | `week3-iac` | Terraform, környezetenként külön kód |
| 4. | `week4-pipeline-tf` | GitHub Actions pipeline, workspace-ek, ruleset, a Kubernetes-komponensek Helmmel Terraformból |
| 5. | `week5-argocd-basics` | Argo CD, Application-ök Terraformból, Entra ID-belépés, lépcsőzetes apply |
| 6. | `week6-gitops` | App of apps, környezetenkénti Argo CD-repó, minden változás egy commit |
| 7. | `week7-baseline` | Terraform-modulok, a platform Helm chartja (`aks-baseline`), irányított szabadság |
| 8. | `week8-ephemeral-envs` | Kérészéletű környezet pull requestenként, éjszakai takarítás; helm unittest |

## Gyorsindítás

```bash
az login && ./bootstrap/01-azure-github-identity.sh        # egyszer
gh auth login && ./bootstrap/02-github-repo.sh secrets     # egyszer: repo secretek
./bootstrap/02-github-repo.sh default-branch               # egyszer: alapértelmezett ág
./bootstrap/02-github-repo.sh environments                 # egyszer: jóváhagyás a sandbox utáni környezetekhez
./bootstrap/02-github-repo.sh github-token                 # egyszer (és lejáratkor): a környezetek Argo CD-repóihoz
./bootstrap/02-github-repo.sh ruleset                      # egyszer, az első sikeres futás után
```

Egy környezet igénylése: ág, `terraform/environments/<env>.tfvars` a sablonból, pull request (lásd a leírás 3. fejezetét). Lebontás: `./scripts/lebontas.sh <env>`. A PR-környezetekhez nincs teendő (kézi takarítás: `gh workflow run ephemeral-cleanup.yml --ref platformeng-w3`).
