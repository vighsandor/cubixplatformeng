# Cubix Platform Engineering – Project X miniplatform

**7. hét: Template-ek** (tag: `week7-baseline`, fő ág: `platformeng-w3`)

A Project X fejlesztői pull requesttel igényelnek környezetet. A GitHub Actions pipeline pull requestre `fmt` + `validate` + `plan` lépést futtat, a fő ágra merge után `apply`-t (először a sandboxra, a többi környezetre jóváhagyással). A 7. héttől a kód **template-ekből** épül:

- **Terraform-modulok** (`terraform/modules/`): `aks`, `dns`, `argocd`, `aks-baseline`. A root modul (`terraform/`) csak összeköti őket a környezet bemeneteivel.
- **A platform Helm chartja: [`charts/aks-baseline`](charts/aks-baseline)** (ugyanebben a repóban). Az Argo CD projektek, a product-namespace-ek, a Traefik, a cert-manager + ClusterIssuer és az External DNS ebben vannak; a Terraform már csak ezt az egy chartot telepíti (`apps/aks-baseline.yaml` a környezet Argo CD-repójában), és átadja neki a környezetfüggő értékeket.

## Leadott anyagok

| Elvárás | Hol található |
|---|---|
| Az AKS baseline Helm chart, `week7-baseline` taggel | [`charts/aks-baseline`](charts/aks-baseline) (projektek: `templates/argocd-projects.yaml`; ingress controller: `traefik.yaml`; cert-manager + ClusterIssuer: `cert-manager.yaml`; External DNS: `external-dns.yaml`; bemenet: `values.yaml` + `values.schema.json`; ellenőrzés: [`.github/workflows/aks-baseline-lint.yml`](.github/workflows/aks-baseline-lint.yml)). A tag ezen a repón: `week7-baseline` |
| A Terraform a régiek helyett csak az aks-baseline-t telepíti | [`terraform/aks-baseline.tf`](terraform/aks-baseline.tf) → [`terraform/modules/aks-baseline`](terraform/modules/aks-baseline) (`apps/aks-baseline.yaml` + a gyökér-alkalmazás). A demóalkalmazás nem része: [`terraform/demo-app.tf`](terraform/demo-app.tf) a „fejlesztőcsapat” külön fájlja (`apps/colors.yaml`) |
| A Terraform-kód modulokra bontása | [`terraform/modules/aks`](terraform/modules/aks), [`dns`](terraform/modules/dns), [`argocd`](terraform/modules/argocd), [`aks-baseline`](terraform/modules/aks-baseline); a futó környezetek state-jének költöztetése: [`terraform/migracio.tf`](terraform/migracio.tf) (`moved`) |
| A segédscript alapján az erőforrások listája | [`kimenetek/segedscript-kimenet-sbx-w7.md`](kimenetek/segedscript-kimenet-sbx-w7.md) (segédscript: [`segedscript/7-templates-5-homework.sh`](segedscript/7-templates-5-homework.sh), futtató: [`scripts/segedscript-futtatas.sh`](scripts/segedscript-futtatas.sh)) |
| Frissített leírás | [`dokumentacio/kornyezetigenyles.md`](dokumentacio/kornyezetigenyles.md) (7.0) |

## Döntések

- **Irányított szabadság.** A chart csak azt kérdezi, ami környezetenként tényleg más: a fejlesztők csoportja, a product-namespace-ek, a Let's Encrypt kapcsolattartó és az External DNS azonosítói. Konvenció (nem paraméter): mi van a baseline-ban, a namespace-ek, a chartverziók, az IngressClass, a ClusterIssuer. A Let's Encrypt környezete számolt érték (`prod` → production, minden más → staging). A bemenetet a `values.schema.json` kényszeríti ki: kötelező mezők, formátumok, és platform-namespace nem lehet product-namespace.
- **Egy repó, egy folyamat.** A chart ugyanebben a repóban van, és ugyanúgy pull requesttel változik, mint a Terraform-kód; a környezetek a fő ágat követik (`aks_baseline_revision`), szükség esetén egy tagre rögzíthetők.
- **A ClusterIssuer a cert-manager Application második forrása**, a 100-as szinkronizálási hullámban: csak a kész cert-manager (CRD, webhook) után jön létre.
- **A 6. heti visszajelzés alapján** megtartottam a projektszerepköröket és a generált Application-öket, engedélyezett namespace-eket; a generálás most a Terraformból a Helm-template-ekbe költözött.

## Korábbi hetek

| Hét | Tag | Tartalom |
|---|---|---|
| 3. | `week3-iac` | Terraform, környezetenként külön kód |
| 4. | `week4-pipeline-tf` | GitHub Actions pipeline, workspace-ek, ruleset, a Kubernetes-komponensek Helmmel Terraformból |
| 5. | `week5-argocd-basics` | Argo CD, Application-ök Terraformból, Entra ID-belépés, lépcsőzetes apply |
| 6. | `week6-gitops` | App of apps, környezetenkénti Argo CD-repó, minden változás egy commit |
| 7. | `week7-baseline` | Terraform-modulok, a platform Helm chartja (`aks-baseline`), irányított szabadság |

## Gyorsindítás

```bash
az login && ./bootstrap/01-azure-github-identity.sh        # egyszer
gh auth login && ./bootstrap/02-github-repo.sh secrets     # egyszer: repo secretek
./bootstrap/02-github-repo.sh default-branch               # egyszer: alapértelmezett ág
./bootstrap/02-github-repo.sh environments                 # egyszer: jóváhagyás a sandbox utáni környezetekhez
./bootstrap/02-github-repo.sh github-token                 # egyszer (és lejáratkor): a környezetek Argo CD-repóihoz
./bootstrap/02-github-repo.sh ruleset                      # egyszer, az első sikeres futás után
```

Egy környezet igénylése: ág, `terraform/environments/<env>.tfvars` a sablonból, pull request (lásd a leírás 3. fejezetét). Lebontás: `./scripts/lebontas.sh <env>`.
