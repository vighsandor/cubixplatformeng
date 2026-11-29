# Cubix Platform Engineering – Project X miniplatform

**6. hét: GitOps** (tag: `week6-gitops`, fő ág: `platformeng-w3`)

A Project X fejlesztői pull requesttel igényelnek környezetet. A GitHub Actions pipeline pull requestre `fmt` + `validate` + `plan` lépést futtat, a fő ágra merge után `apply`-t (először a sandboxra, a többi környezetre jóváhagyással). A Terraform felépíti az Azure- és Entra ID-erőforrásokat, telepíti az **Argo CD**-t és a **gyökér-alkalmazást** (app of apps). Minden mást – az Argo CD-projekteket, a platformkomponensek és a demóalkalmazás Application-jeit – a Terraform a környezet saját GitHub-repójába commitolja, és az Argo CD onnan, **gitből** veszi és tartja folyamatosan a kívánt állapotban.

## Leadott anyagok

| Elvárás | Hol található |
|---|---|
| App of apps: a gyökér-alkalmazáson kívül mindent gitből vesz az Argo CD | [`terraform/argocd.tf`](terraform/argocd.tf) (`helm_release.root_app`: `cluster-root-app`), [`terraform/argocd-repo.tf`](terraform/argocd-repo.tf) (`github_repository`, `github_repository_file`) |
| A deployment pipeline: csak a gyökér-alkalmazás megy közvetlenül az Argo CD-be, a többi a GitHub-repóba | [`.github/workflows/terraform.yml`](.github/workflows/terraform.yml) (`GITHUB_TOKEN` ← `TERRAFORM_GITHUB_TOKEN`), a token beállítása: [`bootstrap/02-github-repo.sh`](bootstrap/02-github-repo.sh) `github-token` |
| A colors alkalmazás tagje `red`-re, majd revert | a repó *Pull requests* fülén és a commit-történetben: „colors: red” és „Revert …”, a hozzájuk tartozó *Actions*-futásokkal; a változó: [`terraform/demo-app.tf`](terraform/demo-app.tf) `demo_app_color` |
| Export a sandbox Argo CD-repójából | [`kimenetek/argocd-resources-sbx.md`](kimenetek/argocd-resources-sbx.md) és [`kimenetek/argocd-resources-sbx.tar.gz`](kimenetek/argocd-resources-sbx.tar.gz) (készítő: [`scripts/argocd-repo-export.sh`](scripts/argocd-repo-export.sh)); a repó: <https://github.com/vighsandor/project-x-sbx-argocd-resources> |
| A segédscript alapján az erőforrások listája | [`kimenetek/segedscript-kimenet-sbx.md`](kimenetek/segedscript-kimenet-sbx.md) (futtató: [`scripts/segedscript-futtatas.sh`](scripts/segedscript-futtatas.sh)) |
| Frissített leírás | [`dokumentacio/kornyezetigenyles.md`](dokumentacio/kornyezetigenyles.md) (6.0) |

## Az 5. heti visszajelzések alapján változott

- **Jogosultság az AppProjecten.** A fejlesztők írási joga a `product` AppProject `developer` szerepkörébe került (a fejlesztők Entra ID-csoportjával); a globális RBAC csak az admin és az olvasási jogot adja. Több product projektnél mindegyik a saját csapatához rendelheti a jogokat.
- **A product projekt nem kezel cluster-szintű erőforrást.** A `clusterResourceWhitelist` kikerült belőle. Mivel a `CreateNamespace=true` a namespace-t is a projekt jogával hozná létre, a product-alkalmazások namespace-eit a platform adja (`product_namespaces` → `product-namespaces` alkalmazás).
- **`sourceRepos: ["*"]`** mindkét projektben.
- **Service principal (Enterprise application) nem kell** az Argo CD Entra ID-belépéséhez, ezért a Terraform nem is hoz létre; a korábbi megkerülő megjegyzések kikerültek.

## Korábbi hetek

| Hét | Tag | Tartalom |
|---|---|---|
| 3. | `week3-iac` | Terraform, környezetenként külön kód |
| 4. | `week4-pipeline-tf` | GitHub Actions pipeline, workspace-ek, ruleset, a Kubernetes-komponensek Helmmel Terraformból |
| 5. | `week5-argocd-basics` | Argo CD, Application-ök Terraformból, Entra ID-belépés, lépcsőzetes apply |
| 6. | `week6-gitops` | App of apps, környezetenkénti Argo CD-repó, minden változás egy commit |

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
