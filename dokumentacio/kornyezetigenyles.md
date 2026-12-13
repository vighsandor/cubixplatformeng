# Környezetigénylési folyamat – Project X miniplatform (pipeline + Terraform-modulok + Argo CD, GitOps, aks-baseline, kérészéletű környezetek)

Ebben a dokumentumban leírom, hogyan működik nálam az új futtatókörnyezetek igénylése és kiszolgálása. Két nézőpontot rögzítek:

1. **A fejlesztői oldal:** mit kell tennie egy fejlesztőnek, ha új környezetet szeretne kapni (3. fejezet).
2. **Az üzemeltetői oldal:** mit csinálok én platform engineerként, amikor beérkezik egy igénylés (4. fejezet).

A folyamat alapja a `project-x` **sandbox** (`sbx`) és **dev** környezet. Ezeket először kézzel (ClickOps) építettem fel, aztán Terraform-kódba ültettem át, a 4.0-s verzióban pedig **a kód már csak GitHub Actions pipeline-ból fut**. Az 5.0-s verziótól a Kubernetesen belüli komponenseket **Argo CD** telepíti és tartja folyamatosan a kívánt állapotban, a 6.0-tól pedig **GitOps** módon: az Argo CD a leírókat a környezet saját GitHub-repójából veszi (app of apps), a clusterbe közvetlenül csak az Argo CD és a gyökér-alkalmazás kerül. A 7.0-tól a kód **template-ekből** épül: a Terraform-kód **modulokra** bomlik (AKS, DNS, Argo CD, aks-baseline), a platform Kubernetesen belüli része pedig egy saját **Helm chart** (`charts/aks-baseline`, ugyanebben a repóban), amelyet a környezetek csak felparamétereznek. Egy környezet igénylése ma egy **pull request**: a fejlesztő leírja a kívánt környezetet, a pipeline megmutatja, mi fog történni, és a merge után létre is hozza. A 8.0-tól **minden pull request saját, kérészéletű környezetet kap** (`pr<szám>`): a PR megnyitásakor létrejön, a lezárásakor (merge-dzsel vagy anélkül) és minden este törlődik (4.10).

**Az alap DNS-zónám:** `vighsandor.az.cubix-pe.hu`. Minden környezet ez alá kap saját alzónát.

**A repó:** <https://github.com/vighsandor/cubixplatformeng> (Terraform, a platform Helm chartja, pipeline, dokumentáció). A fő ág a `platformeng-w3`. A 8. heti állapot tagje `week8-ephemeral-envs`; a 7. hetié `week7-baseline`, a 6. hetié `week6-gitops`, az 5. hetié `week5-argocd-basics`, a 4. hetié `week4-pipeline-tf`.

### Változásnapló

| Verzió | Tartalom |
|---|---|
| 1.0 | ClickOps-alapinfrastruktúra: AKS, Traefik, Azure DNS alzóna kézi A rekordokkal, cert-manager, Let's Encrypt |
| 2.0 | Entra ID-integráció és automatikus DNS: jogosultság csak Entra ID-csoportoknak; External DNS managed identityvel és workload identity federationnel, titok nélkül |
| 3.0 | Infrastructure as Code: az Azure- és Entra ID-erőforrások Terraformból, környezetenként külön kódkönyvtárban és state-tel; a Kubernetesen belüli rész még kézi Helm |
| **4.0** | **Pipeline és teljes IaC.** A Terraform GitHub Actionsből fut (pull requestre `fmt` + `validate` + `plan`, a fő ágra merge után `apply`), a GitHub titok nélkül, workload identity federationnel jelentkezik be az Azure-ba. A fő ágat ruleset védi. **A környezetigénylés egy pull request** (3. fejezet). A Kubernetesen belüli komponenseket (Traefik, External DNS, cert-manager, ClusterIssuer, demóalkalmazás) is a Terraform telepíti. Egy kód, több környezet: **Terraform workspace-ek** és környezetenkénti `tfvars`, workspace-védelemmel. Az Entra ID-csoportok külön fájlba kerültek, a tagokat név és UPN alapján adom meg (a Terraform keresi ki az object ID-t), és magam is tagja vagyok minden csoportnak, hogy a jogosultságok működés közben is látszódjanak. |
| **5.0** | **Argo CD (GitOps-alapok).** A Terraform közvetlenül már csak az Argo CD-t telepíti (Helm). A platformkomponensek (Traefik, External DNS, cert-manager, ClusterIssuer) és a demóalkalmazás **Argo CD Application-ök**, amelyeket a Terraform hoz létre a `bedag/raw` charttal. Két Argo CD-projekt: **platform** (közös infrastruktúra) és **product** (a fejlesztők alkalmazásai). Minden Application **AutoSync** (prune + selfHeal) és **finalizer** beállítással fut, és Terraform-szinten az Argo CD-től és a projektektől függ. Az Argo CD-be **Entra ID-fiókkal** lehet belépni (OIDC, titok nélkül, workload identityvel), a jogosultságot a környezet Entra ID-csoportjai adják; a helyi admin fiók ki van kapcsolva. **A 4. heti visszajelzések alapján:** nincs külön igénylőlap, az igénylés minden adata (igénylő, csapat, indoklás, jóváhagyó) a környezet `tfvars` fájljának `request` blokkjába került, a Terraform ellenőrzi és a state-ben is rögzíti (`terraform_data.request`); merge után **először csak a sandbox** frissül, a többi környezet csak annak sikere után és **kézi jóváhagyással** (GitHub environment: `promotion`). |
| **6.0** | **GitOps: app of apps.** Környezetenként egy GitHub-repó (`<projekt>-<env>-argocd-resources`), amelybe a Terraform commitolja az Argo CD leíróit (projektek, Application-ök). A clusterbe a Terraform közvetlenül csak az Argo CD-t és a **gyökér-alkalmazást** (`cluster-root-app`) telepíti; minden mást az Argo CD a repóból vesz. Minden változás egy commit, egy revert-tel visszaállítható. A colors demóalkalmazás színe (`demo_app_color`) `tfvars`-ból állítható. **Az 5. heti visszajelzések alapján:** a fejlesztők joga az AppProject szerepköreiben van (projektenként skálázható); a product projekt semmilyen cluster-szintű erőforrást nem kezel, a namespace-eit a platform adja (`product_namespaces`); a `sourceRepos` mindkét projektben `*`; az Argo CD-hez nem kell service principal (Enterprise application), ezért a Terraform nem is hoz létre. |
| **7.0** | **Template-ek: Terraform-modulok és platform Helm chart.** A Terraform-kód modulokra bomlott (`terraform/modules/`): **`aks`** (resource group, VNet, a cluster és a csoportok jogai), **`dns`** (alzóna, delegáció, az External DNS Azure-identitása), **`argocd`** (telepítés, Entra ID-belépés), **`aks-baseline`** (a környezet Argo CD-repója és a gyökér-alkalmazás). A modulok csak bemeneteken és kimeneteken keresztül kapcsolódnak; a futó környezetek state-jét `moved` blokkok költöztetik az új címekre. A platform Kubernetesen belüli része (Argo CD projektek, product-namespace-ek, Traefik, cert-manager + ClusterIssuer, External DNS) **egyetlen Helm chart** lett (`charts/aks-baseline`): a Terraform már csak ezt telepíti egy Argo CD Application-nel (`apps/aks-baseline.yaml`), és átadja neki a környezetfüggő értékeket. **Irányított szabadság:** a chart csak azt kérdezi, ami környezetenként tényleg más (azonosítók, címek, csoportok); a namespace-ek, a chartverziók, az IngressClass, a ClusterIssuer konvenció. A bemenetet `values.schema.json` ellenőrzi; a Let's Encrypt környezete nem bemenet, hanem a környezet nevéből számolt érték. A ClusterIssuer a cert-manager Application második forrása, saját szinkronizálási hullámmal (a cert-manager után). A demóalkalmazás nem része a baseline-nak: a fejlesztőcsapat alkalmazásaként külön fájl a környezet repójában. **A 6. heti visszajelzés alapján** megtartottam, ami bevált: a fejlesztők joga a projekt szerepkörében van, és az Application-ök, a projektek engedélyezett namespace-ei és a product-namespace-ek generáltak; a generálás most a Terraformból a chart template-jeibe költözött. |
| **8.0** | **Kérészéletű környezetek pull requestenként.** Minden pull request (a `platformeng-w3` ágra) saját környezetet kap: **`pr<szám>`** (workspace, erőforrásnevek, DNS-alzóna: `project-x.pr21.vighsandor.az.cubix-pe.hu`). A PR megnyitásakor, újranyitásakor és minden új commitjánál a `.github/workflows/ephemeral-env.yml` létrehozza / frissíti, a PR lezárásakor (merge-dzsel vagy anélkül) lebontja és törli a workspace-ét; minden este a `.github/workflows/ephemeral-cleanup.yml` minden `pr<szám>` környezetet lebont (a PR következő commitja újra létrehozza). A folyamat a PR-ben követhető: minden futás hozzászól a PR-hez (állapot, címek, a futás linkje). **Konvenció a stabil környezetektől való megkülönböztetésre:** a `pr<szám>` név a kérészéletű környezeteké, stabil környezet nem kaphatja meg (a Terraform ellenőrzi); a kérészéletű környezetek bemenete egy közös fájl (`environments/ephemeral/pr.tfvars`), ezért nem kerülnek a stabil környezetek listájára; címkéjük `lifecycle = ephemeral` és `pull_request = #<szám>`. A PR-környezet a PR commitjának chartját telepíti, így a chart változása is élő clusteren próbálható ki a merge előtt. **A 7. heti visszajelzések alapján:** a modulok kimenetei egész objektumok (pl. `module.aks.cluster`), a modulokon belül témánként külön fájlok (pl. `aks`: `cluster.tf`, `network.tf`, `identity.tf`, `rbac.tf`); a lefutott `moved` blokkokat (`migracio.tf`) töröltem; a chart sémája a JSON Schema `format` kulcsszavát használja (`uuid`, `email`, `hostname`) a reguláris kifejezések helyett, külön `definitions` nélkül; a chart viselkedését **helm unittest** esetek ellenőrzik (`charts/aks-baseline/tests/`). |

**A dokumentumban használt változók:**

| Változó | Jelentés | Példa |
|---|---|---|
| `<projekt>` | A projekt rövid azonosítója | `project-x` |
| `<env>` | A környezet rövid jele: `sbx`, `dev`, `test`; egy pull request kérészéletű környezete: `pr<szám>` | `dev`, `pr21` |
| `<app>` | Az alkalmazás (hosztnév) rövid neve | `colors` |

---

## 1. Mit ad a platform? Képességek és megkötések

**Miért van szükség platformra?** Platform nélkül minden fejlesztőcsapat maga építené fel ugyanazokat az infrastrukturális alapokat. Ebből három probléma következik: ugyanazt a munkát többször végzik el, a csapatok eltérő, nem standardizált megoldásokra jutnak, és a fejlesztőkre olyan teher kerül, ami nem a fő feladatuk. A platform ezt úgy oldja meg, mint egy kollégium. Én adom az infrastruktúrát (a „szobát” és a közműveket), a projekt pedig csak beköltözik. Cserébe a platformnak a képességei mellett **szabályai is vannak**, és ezeket a platform be is tartatja.

### 1.1 Képességek

Minden igényelt környezet egy **önálló, minimális, de teljes értékű AKS-alapú futtatókörnyezet**:

| Képesség | Megvalósítás |
|---|---|
| Kubernetes cluster | Azure Kubernetes Service (AKS), egy `system` node pool |
| Hozzáférés | Microsoft Entra ID-alapú bejelentkezés; Azure RBAC jogosultságok Entra ID-csoportokon keresztül; helyi fiókok tiltva |
| HTTP(S) belépési pont | Traefik ingress controller Azure Load Balancerrel; minden HTTP kérést HTTPS-re irányít át |
| Névfeloldás | Saját Azure DNS alzóna: `<projekt>.<env>.vighsandor.az.cubix-pe.hu`. A rekordokat az External DNS automatikusan létrehozza az Ingress-erőforrások alapján. |
| TLS-tanúsítvány | cert-manager, Let's Encrypt `ClusterIssuer` (`letsencrypt`) |
| GitOps | A környezet Kubernetesen belüli kívánt állapota egy git-repóban van (`<projekt>-<env>-argocd-resources`): minden változás egy commit, a története visszakereshető, és egy revert-tel visszaállítható. Az Argo CD a repót folyamatosan követi (pull), és a clustert hozzá igazítja. |
| Folyamatos telepítés (CD) | Argo CD: `https://argocd.<projekt>.<env>.vighsandor.az.cubix-pe.hu`. Folyamatosan összeveti a kívánt és a valós állapotot, az eltérést (drift) megmutatja és automatikusan visszaállítja. A fejlesztők a **product** projektben saját alkalmazást is telepíthetnek vele. |
| Bejelentkezés az Argo CD-be | Entra ID-fiókkal (*LOG IN VIA ENTRA ID*), a jog a környezet csoportjaiból jön; jelszót nem kell kimásolni egyetlen secretből sem |
| Gépi identitás | Workload identity federation: a clusterben futó platformkomponensek (External DNS, Argo CD), és a pipeline is titkos kulcs nélkül érik el az Azure-t és az Entra ID-t |
| Önkiszolgálás | Környezetet pull requesttel lehet igényelni; a pipeline a merge után emberi kattintgatás nélkül felépíti |
| Reprodukálhatóság | Minden környezet ugyanabból a Terraform-kódból jön létre; két környezet között csak a `tfvars` fájl és a workspace különbözik |
| Kérészéletű környezet pull requestenként | Minden pull requestnek a pipeline egy teljes, saját környezetet épít (`pr<szám>`), és a PR-ben megírja a címeit. Új commitnál frissül, a PR lezárásakor és minden este törlődik (3.8, 4.10). |
| Platform-alapcsomag | Az `aks-baseline` Helm chart (`charts/aks-baseline`): minden környezet ugyanazt a platformot kapja (projektek, ingress, DNS, tanúsítványok), a környezetek csak a saját azonosítóikat adják át. A chart ugyanúgy pull requesttel változik, mint a Terraform-kód. |

Az eredmény: a fejlesztő egyetlen Ingress-erőforrással **névvel elérhető, TLS-sel védett** végpontot kap, emberi beavatkozás nélkül, az alkalmazását pedig az Argo CD folyamatosan a kívánt állapotban tartja.

### 1.2 Megkötések és a mögöttük álló döntéseim

| Terület | Szabály | Indoklás |
|---|---|---|
| Régió | Sweden Central | Itt van biztosított kvótám, és minden környezet egy helyen fut. |
| Méret | 1 node, `Standard_D2as_v5` (2 vCPU, 8 GiB RAM) | A kvóta szűkös: a Standard DASv5 családra 4 vCPU, a régióra összesen 8 vCPU jut. Nagyobb gépet csak indoklással adok. |
| Frissítés | Az automatikus frissítés ki van kapcsolva | Rövid életű, eltakarítandó környezetekről van szó; a verziót én tartom kézben (Terraform-változó). |
| **Változtatás** | **Minden változás pull requesten keresztül megy, és csak a pipeline módosítja az infrastruktúrát** | A fő ágra közvetlenül senki nem pusholhat (én sem). Minden változáshoz tartozik egy plan, egy review és egy futási napló: visszakövethető, ki, mit, mikor és miért változtatott (auditálhatóság). A portálon kézzel nem módosítok, mert az driftet okoz. |
| **Élesítés sorrendje** | Merge után először csak a sandbox (`sbx`) frissül; a többi környezet csak annak sikere után, kézi jóváhagyással | A `validate` és a `plan` nem szűr ki mindent (pl. egy hibás Helm-érték csak telepítéskor derül ki). Ha valami mégis rossz, a sandboxon látszik először, és nem viszem tovább. |
| Jogosultság | Jogot csak Entra ID-csoport kap, személy soha. Egyetlen kivétel a pipeline gépi identitása (4.3). | Csoportokkal a jogosultságkezelés skálázható és követhető. Ha valaki elhagyja a projektet, elég kivenni a csoportból (egy sor törlése a `tfvars`-ból). |
| Gépi hozzáférés | Titkos kulcsot nem használok; a gépi identitás managed identity, federated credentiallel | A lejáró, kézzel forgatandó titkok kezelése hibalehetőség és biztonsági kockázat. A GitHub repóban nincs Azure-jelszó, csak azonosítók. |
| Legkisebb jogosultság | Az External DNS identitása csak *DNS Zone Contributor* szerepkört kap, és csak a saját környezete alzónáján | Ha egy környezet komponense kompromittálódik, más környezet DNS-éhez akkor sem fér hozzá. |
| DNS | A hosztnevek automatikusan jönnek létre, de csak a környezet saját alzónáján belül | Az External DNS `domainFilters` beállítása a zónán kívüli hosztneveket figyelmen kívül hagyja. |
| TLS | Let's Encrypt **staging** végpont | Az éles Let's Encrypt ugyanarra a névre nagyjából heti 5 tanúsítványt ad ki; a stagingnél ez a korlát jóval magasabb, így szabadon lehet újraépíteni. Ára, hogy a böngésző „nem biztonságos” figyelmeztetést ad. |
| Platformkomponensek | A Traefiket, az External DNS-t, a cert-managert és a ClusterIssuert az Argo CD **platform** projektje kezeli, AutoSync + selfHeal beállítással | Ha valaki kézzel módosít vagy töröl valamit (`kubectl edit`, `kubectl delete`), az Argo CD perceken belül visszaállítja. A platform namespace-eibe a **product** projektből nem lehet telepíteni. |
| **Irányított szabadság** | A platform template-jei (Terraform-modulok, `aks-baseline` chart) csak azt kérdezik, ami környezetenként tényleg eltér; a többi konvenció (nevek, namespace-ek, verziók, IngressClass, ClusterIssuer). A kötelező bemenetet a template ki is kényszeríti (`validation`, `values.schema.json`). | A felhasználónak ne kelljen olyan kérdésre válaszolnia, ami nem az ő döntése (kognitív terhelés); ami tilos, azt a template eleve ne engedje (pl. platform-namespace a product projektben); a chartok verzióját nem környezetenként, hanem kiadásként emelem. |
| Élettartam | A lejárati dátum után megszüntetem a környezetet, ha nem kérik a meghosszabbítását | A nem használt infrastruktúra pénzbe kerül és foglalja a kvótát. A lebontás egy kézzel indítható pipeline (4.8). |
| **Kérészéletű környezetek** | A `pr<szám>` környezet a PR lezárásakor és **minden este** törlődik; nem hosszabbítható, és kézzel nem módosítható. A név (`pr<szám>`) a kérészéletű környezeteké. A kvóta miatt az sbx mellett egyszerre egy PR-környezet fér el (2 + 2 vCPU a 4 vCPU-s DASv5-kvótából). | A legdrágább környezet az, amelyikre várni kell (4.10: költség). Ami este eltűnik, azt nem lehet kézzel „megjavítani”: minden csak a kódon keresztül változhat, így a PR-környezet pontosan azt mutatja, amit a merge után kapunk. Az éjszakai takarítás a PR lezárásakor megmaradt környezetet is eltünteti. |

---

## 2. Elnevezési konvenció

Minden erőforrás nevébe beleteszem a **projekt** és a **környezet** jelét, a komponensek nevében pedig a **komponens** nevét is. A Terraform-kódban ezt egyetlen származtatott érték biztosítja: `local.resource_basename = "${var.project_name}-${var.env_name}"`. A nevek így nem gépelhetők el, és két környezet nem ütközhet.

### 2.1 Azure-erőforrások (környezetenként)

| Erőforrás | Minta | `sbx` | `dev` | Terraform-erőforrás |
|---|---|---|---|---|
| Resource group (AKS) | `<projekt>-<env>-aks` | `project-x-sbx-aks` | `project-x-dev-aks` | `module.aks.azurerm_resource_group.aks` |
| AKS cluster | `<projekt>-<env>` | `project-x-sbx` | `project-x-dev` | `module.aks.azurerm_kubernetes_cluster.aks` |
| Infrastruktúra (node) resource group | `<projekt>-<env>-aks-nodes` | `project-x-sbx-aks-nodes` | `project-x-dev-aks-nodes` | (az AKS hozza létre) |
| Virtuális hálózat | `<projekt>-<env>-network` | `10.224.0.0/12` | `10.240.0.0/12` | `module.aks.azurerm_virtual_network.aks` |
| Alhálózat (node-ok) | `<projekt>-<env>-aks-nodes` | `10.224.0.0/24` | `10.240.0.0/24` | `module.aks.azurerm_subnet.aks_nodes` |
| Managed identity (AKS) | `<projekt>-<env>-aks` | `project-x-sbx-aks` | `project-x-dev-aks` | `module.aks.azurerm_user_assigned_identity.aks` |
| Managed identity (External DNS) | `<projekt>-<env>-externaldns` | `project-x-sbx-externaldns` | `project-x-dev-externaldns` | `module.dns.azurerm_user_assigned_identity.external_dns` |
| Federated credential (External DNS) | `external-dns` | `external-dns` | `external-dns` | `module.dns.azurerm_federated_identity_credential.external_dns` |
| Entra ID-alkalmazás (Argo CD SSO) | `<projekt>-<env>-argocd` | `project-x-sbx-argocd` | `project-x-dev-argocd` | `module.argocd.azuread_application.argocd` (+ federated credential `argocd-server`; service principal nem kell hozzá) |
| GitHub-repó (Argo CD leírók) | `<projekt>-<env>-argocd-resources` | `project-x-sbx-argocd-resources` | `project-x-dev-argocd-resources` | `module.aks_baseline.github_repository.argocd_resources` (+ `apps/aks-baseline.yaml`, `apps/colors.yaml`) |
| Resource group (DNS) | `<projekt>-<env>-dns` | `project-x-sbx-dns` | `project-x-dev-dns` | `module.dns.azurerm_resource_group.dns` |
| DNS alzóna | `<projekt>.<env>.vighsandor.az.cubix-pe.hu` | `project-x.sbx.…` | `project-x.dev.…` | `module.dns.azurerm_dns_zone.env` |
| NS-delegáció a szülőzónában | `<projekt>.<env>` | `project-x.sbx` | `project-x.dev` | `module.dns.azurerm_dns_ns_record.delegation` |
| Terraform workspace | `<env>` | `sbx` | `dev` | – |
| Terraform state (blob) | `<projekt>.tfstateenv:<env>` | `project-x.tfstateenv:sbx` | `project-x.tfstateenv:dev` | (backend, workspace-enként) |
| Bemenetek | `terraform/environments/<env>.tfvars` | `sbx.tfvars` | `dev.tfvars` | – |

### 2.2 Közös, egyszer létrehozott erőforrások (`course-baseline`)

| Erőforrás | Név | Szerep |
|---|---|---|
| DNS-zóna | `vighsandor.az.cubix-pe.hu` | a szülőzóna; a környezetek ide delegálnak |
| Storage account + container | `platencbvighsandor` / `tfstate` | a Terraform state |
| Managed identity | `github-repos` | **a pipeline identitása** (4.2) |
| GitHub-secret | `TERRAFORM_GITHUB_TOKEN` | a Terraform github providerének tokenje: ezzel hozza létre és írja a környezetek Argo CD-repóit (4.2) |

> Az Argo CD Entra ID-alkalmazása környezetenként külön van, mert a visszahívási cím (`https://argocd.<projekt>.<env>…/auth/callback`) és a workload identity federation (a cluster OIDC-kibocsátója) is környezetfüggő.

### 2.3 Entra ID-csoportok (környezetenként, `entra.tf`)

| Csoport | Minta | Tagok (`tfvars`) | Szerepkörök a clusteren | Argo CD-szerepkör |
|---|---|---|---|---|
| Platformadminok | `<projekt>-<env>-platform-admins` | `platform_admins` (én) + `platform_admin_service_principals` (a pipeline: `github-repos`) | Azure Kubernetes Service **RBAC Cluster Admin**, **Cluster User Role**; a pipeline identitása ezen felül közvetlenül is RBAC Cluster Admin (4.3) | `role:admin` |
| Fejlesztők (írás) | `<projekt>-<env>-developers` | `developers` | Azure Kubernetes Service **RBAC Writer**, **Cluster User Role** | globálisan `role:readonly`; a **product** projektben a projekt `developer` szerepköre: alkalmazást hozhat létre, módosíthat, szinkronizálhat, törölhet, és láthatja a logokat |
| Olvasók | `<projekt>-<env>-readers` | `readers` | Azure Kubernetes Service **RBAC Reader**, **Cluster User Role** | `role:readonly` |

Az Argo CD a belépéskor kapott Entra ID-tokenben lévő csoport-azonosítók (`groups` claim) alapján dönt; a csoportok object ID-ját a Terraform írja be. A globális szerepköröket (admin, olvasás) az Argo CD RBAC-beállítása (`policy.csv`) adja, a projekthez kötött írási jogot pedig az AppProject `roles` mezője (`proj:product:developer`, a fejlesztők csoportjával). Így egy újabb product projekt a saját csapatának adhat jogot, a globális beállításhoz nem kell nyúlni. Aki egyik csoportnak sem tagja, be tud lépni, de semmit nem lát (`policy.default` üres).

A tagokat **név → UPN** párokkal adom meg (pl. `vighsandor = "…@….onmicrosoft.com"`), az object ID-t a Terraform keresi ki (`data "azuread_user"`). A plan így ember által olvasható nevet mutat (`azuread_group_member.env["developers/vighsandor"]`), és a `tfvars` önmagában is dokumentálja, ki milyen jogot kapott. Magam mindhárom csoportnak tagja vagyok, hogy a jogosultságok működését (írás, olvasás) a saját fiókommal is ellenőrizni tudjam.

### 2.4 Kubernetes-objektumok

**A Terraform közvetlenül a clusterbe** (`helm_release`, az `argocd` namespace-ben) csak két dolgot telepít:

| Mit | Helm release | Chart (verzió) |
|---|---|---|
| Argo CD | `argocd` | `argo-cd` (10.18.2, Argo CD v3.6) |
| A gyökér-alkalmazás (`cluster-root-app`, app of apps) | `cluster-root-app` | `bedag/raw` (2.0.2) |

**A környezet Argo CD-repójába** (`<projekt>-<env>-argocd-resources`, `apps/` könyvtár) a Terraform két fájlt commitol:

| Fájl | Mi | Ki adja | Projekt | Forrás (verzió) | Hullám |
|---|---|---|---|---|---|
| `aks-baseline.yaml` | Application: **a platform** (az `aks-baseline` Helm chart) | a platform (`modules/aks-baseline`) | `default` | `cubixplatformeng` repó, `charts/aks-baseline` @ `platformeng-w3` | -1 |
| `colors.yaml` | Application: demóalkalmazás | a „fejlesztőcsapat” (`demo-app.tf`) | `product` | `oci://docker.io/ecklm/colors-demo-app` (1.0.0) | 0 |

**Az `aks-baseline` chart** (ugyanabban az `argocd` namespace-ben) ezeket hozza létre:

| Objektum | Mi | Projekt | Cél-namespace | Forrás (verzió) | Hullám |
|---|---|---|---|---|---|
| AppProject `platform`, `product` | a projektek (`Prune=false`) | – | – | – | -2 |
| Namespace (pl. `colors`) | a product-alkalmazások namespace-ei (`Delete=false`, `Prune=false`) | – | (cluster-szintű) | – | -1 |
| Application `traefik` | ingress controller | `platform` | `ingress-controller` | `traefik` (41.2.0) | 0 |
| Application `cert-manager` | tanúsítványkezelés **és** a `letsencrypt` ClusterIssuer (második forrás, `bedag/raw` 2.0.2, az Application-ön belül a 100-as hullámban) | `platform` | `cert-manager` | `cert-manager` (v1.19.4) | 0 |
| Application `external-dns` | DNS-automatizmus | `platform` | `external-dns` | `external-dns` (1.20.0) | 0 |

**Az Argo CD-projektek:**

| Projekt | Mire való | `sourceRepos` | Cél-namespace-ek | Cluster-szintű erőforrás | Projektszerepkör |
|---|---|---|---|---|---|
| `default` | a gyökér-alkalmazás és az `aks-baseline` (ez hozza létre a másik két projektet) | (alapértelmezett) | `argocd` | – | – |
| `platform` | a közös infrastruktúra | `*` | `ingress-controller`, `external-dns`, `cert-manager`, `kube-system` | bármi (CRD, ClusterRole, webhook, IngressClass, ClusterIssuer) | – |
| `product` | a fejlesztők alkalmazásai | `*` | bármelyik, **kivéve** a platform namespace-eit és az `argocd`-t | **semmi** | `developer` (a fejlesztők csoportja) |

**Hálózati tervezés:** minden környezet saját, át nem fedő `/12` VNet-tartományt kap, hogy egy későbbi peering ne igényeljen újraépítést. A Kubernetes service-tartomány (`10.0.0.0/16`, DNS IP: `10.0.0.10`) clusteren belüli, ezért minden környezetben ugyanaz.

### 2.5 Kérészéletű környezetek (`pr<szám>`)

A kérészéletű környezet **ugyanabból a kódból és ugyanazokkal a modulokkal** épül, mint a stabil környezetek; a 2.1 minden sora érvényes rá, `<env>` = `pr<szám>`. Példa a 21-es pull requestre:

| Erőforrás | Név |
|---|---|
| Terraform workspace, `env_name` | `pr21` (a state: `project-x.tfstateenv:pr21`) |
| AKS, resource group | `project-x-pr21`, `project-x-pr21-aks` |
| DNS-alzóna | `project-x.pr21.vighsandor.az.cubix-pe.hu` (demó: `https://colors.project-x.pr21…`, Argo CD: `https://argocd.project-x.pr21…`) |
| Argo CD-repó | `project-x-pr21-argocd-resources` |
| Entra ID-csoportok | `project-x-pr21-platform-admins`, `…-developers`, `…-readers` |
| Bemenet | `terraform/environments/ephemeral/pr.tfvars` (közös minden PR-környezetnek) + a pipeline: `env_name`, `expires` (holnap), `pull_request`, `aks_baseline_revision` (a PR commitja) |
| VNet | `10.192.0.0/12` – a PR-környezetek közös, fenntartott tartománya (nincs peering, egymással átfedhetnek) |
| Címkék (a 2.1 címkéin felül) | `lifecycle = ephemeral`, `pull_request = #21` |

**A konvenció, amely megkülönbözteti őket a stabil környezetektől:**

- **Név:** `^pr[0-9]+$`. Az éjszakai takarítás ez alapján választja ki a lebontandó workspace-eket, ezért **stabil környezet nem kaphat ilyen nevet**: a Terraform ellenőrzi (`common.tf`, `terraform_data.workspace_guard`, második precondition), és pull request nélkül a `pr<szám>` nevet, pull requesttel pedig a `pr<szám>`-tól eltérő nevet elutasítja.
- **Bemenet:** a stabil környezetek az `environments/<env>.tfvars` fájlok (ezekből készül a `terraform.yml` mátrixa); a PR-környezetek közös fájlja egy alkönyvtárban van (`environments/ephemeral/`), ezért a stabil környezetek listájára nem kerül fel.
- **Címke:** az Azure-ban `lifecycle = ephemeral` (a költségkimutatásban és a portálon is szűrhető), a `pull_request` címke pedig megmondja, melyik PR-é.

---

## 3. Fejlesztői folyamat: hogyan igényelj környezetet?

Ez a fejezet a fejlesztőknek szól. A 4.0-s verziótól **a környezetigénylés egy pull request** a platform repójába. Ennek három előnye van: az igénylés és a megvalósítás ugyanaz a dokumentum; a pipeline már az igényléskor megmutatja, mi fog létrejönni; és minden igénylés, módosítás és jóváhagyás visszakereshető a git-történetben.

### 3.1 A folyamat áttekintése

```
Fejlesztő (te)                                   Platform engineer (én)
──────────────                                   ──────────────────────
1. Ágat nyitsz, felveszed a környezet
   tfvars fájlját, pull requestet nyitsz  ──►
                                                 2. A pipeline automatikusan lefut:
                                                    fmt + validate + plan minden környezetre
                                                 3. Átnézem a PR-t és a plan-t,
                                                    szükség esetén kiegészítem (hálózat)
                                                 4. Merge -> a pipeline apply-ja felépíti
5. Megkapod az átadó üzenetet             ◄──
6. Belépsz az Argo CD-be (Entra ID) és a clusterbe,
   telepíted az alkalmazásod (Argo CD product projekt)
   (a DNS-név és a TLS-tanúsítvány automatikusan elkészül)
7. Módosítás, meghosszabbítás, megszüntetés: újabb pull request
```

### 3.2 1. lépés: készülj fel

1. Legyen **Entra ID-fiókod** a céges tenantban, és tudd a **UPN**-edet (userPrincipalName). Ezzel lépsz be a clusterbe, és ezzel veszlek fel a környezet csoportjaiba. A UPN-t így kérdezheted le: `az ad signed-in-user show --query userPrincipalName -o tsv`.
2. Legyen **GitHub-fiókod**, és olvasási jogod a `vighsandor/cubixplatformeng` repóhoz. Ha nincs, kérd tőlem.
3. Telepítsd a szükséges eszközöket: `git`, `az` (Azure CLI), `kubectl`, `kubelogin`; opcionálisan `helm` és az `argocd` CLI.
4. Döntsd el előre:
   - a **projekt azonosítóját** (rövid, kisbetűs, kötőjeles, például `project-x`);
   - a **környezet nevét**: `sbx` kísérletezésre, `dev` közös fejlesztésre, `test` tesztelésre;
   - **kiknek** kell hozzáférés, és milyen szinten (írás vagy olvasás);
   - **meddig** lesz szükséged a környezetre.

### 3.3 2. lépés: nyiss pull requestet

1. Klónozd a repót, és nyiss egy ágat az igénylésnek:

   ```bash
   git clone https://github.com/vighsandor/cubixplatformeng.git && cd cubixplatformeng
   git switch platformeng-w3 && git pull
   git switch -c igenyles/<projekt>-<env>
   ```

2. Másold le a sablont a környezet nevére, és töltsd ki ([B. függelék](#b-függelék--a-környezet-tfvars-sablonja)):

   ```bash
   cp terraform/environments/_sablon.tfvars.example terraform/environments/<env>.tfvars
   ```

   - `project_name`, `env_name` (egyezzen a fájl nevével), `expires`;
   - a **`request`** blokk: az igénylő UPN-je, a csapat, az indoklás (mire kell) és a jóváhagyó (költséghely). **Külön űrlap nincs:** minden adat itt van, egy helyen; a Terraform ellenőrzi (pl. üres indoklással a plan hibát ad), és a state-ben is megőrzi;
   - `developers` (írás) és `readers` (olvasás): `név = "UPN"` soronként;
   - a hálózati tartományt (`vnet_address_space`, `node_subnet_prefix`) hagyd a sablon szerint, azt én töltöm ki.

3. Commitold és pushold, majd nyiss pull requestet a **`platformeng-w3`** ágra:

   ```bash
   git add terraform/environments/<env>.tfvars
   git commit -m "Környezetigénylés: <projekt> <env>"
   git push -u origin igenyles/<projekt>-<env>
   ```

   A GitHubon a **Compare & pull request** gombbal nyithatod meg. A pull request leírásába elég egy-két mondat (mit kérsz); az adatokat nem kell megismételni, azok a `tfvars`-ban vannak ([A. függelék](#a-függelék--a-pull-request-sablon)).

   > Ha nincs írási jogod a repóhoz, forkold, és onnan nyiss pull requestet; vagy küldd el nekem a kitöltött `tfvars` fájlt, és én nyitom meg a pull requestet helyetted.

### 3.4 3. lépés: kövesd a pull requestet

1. A pull requesten azonnal elindul a **Terraform** pipeline. Környezetenként lefut egy `Terraform Plan (<env>)` job, a pull request alján pedig a `Terraform Plan` ellenőrzés mutatja az összesített eredményt.
2. A job összefoglalójában (*Actions* → a futás → *Summary*) látod, mit hozna létre a plan a környezetedhez (benne az igénylésed adataival: `terraform_data.request`). Új környezetnél ez körülbelül 40 létrehozandó erőforrás, a többi környezetnél pedig `No changes`.
3. **2 munkanapon belül** átnézem: ha kell, kiegészítem (hálózati tartomány), kérdezek, vagy jóváhagyom.
4. A merge után először a sandbox frissül (`Terraform Apply (sbx)`), majd ha ott minden rendben, jóváhagyom a továbbvitelt, és a `Terraform Apply (<env>)` job felépíti a környezetedet (kb. 10–15 perc). A végén **átadó üzenetet** küldök a csatlakozás adataival; ugyanezek a futás összefoglalójában (`terraform output`) is ott vannak.

### 3.5 4. lépés: lépj be az Argo CD-be és a clusterbe

**Argo CD:** nyisd meg a `https://argocd.<projekt>.<env>.vighsandor.az.cubix-pe.hu` címet, és kattints a **LOG IN VIA ENTRA ID** gombra. A céges Entra ID-fiókoddal lépsz be, jelszót nem kell sehonnan kimásolni.

> - A tanúsítvány a Let's Encrypt staging végpontjáról jön, ezért a böngésző figyelmeztet (*Speciális → Tovább*).
> - Az első belépéskor az Entra ID engedélyt kér (*Permissions requested*: bejelentkezés és az alapprofil olvasása). Ezt egyszer kell elfogadni.
> - Ha belépés után üres a felület, nem vagy tagja a környezet egyik csoportjának sem (2.3): kérd a felvételed (pull request a `tfvars`-ra).

Parancssorból: `argocd login argocd.<projekt>.<env>.vighsandor.az.cubix-pe.hu --sso --grpc-web --insecure` (az `--insecure` a staging tanúsítvány miatt kell).

**Kubernetes:**

```bash
az login
az account set --subscription <ELŐFIZETÉS-AZONOSÍTÓ>
az aks get-credentials --resource-group <projekt>-<env>-aks --name <projekt>-<env> --overwrite-existing
kubelogin convert-kubeconfig -l azurecli
kubectl get nodes
```

**Sikeres, ha** a `kubectl get nodes` kiír egy node-ot `Ready` állapotban.

> Ha 403 / Forbidden hibát kapsz (*User does not have access to the resource in Azure*), jelentkezz ki és be újra (`az logout`, majd `az login`; ha ez sem elég: `kubelogin remove-cache-dir`). Az Azure CLI a gyorsítótárából egy korábbi tokent ad, amelyben az új környezet csoportjai még nincsenek benne (`groups` claim), az AKS pedig ezek alapján dönt. Új környezet átadása után ezért mindig friss bejelentkezés kell.

### 3.6 5. lépés: telepítsd az alkalmazásod

Az alkalmazásod Argo CD Application-ként telepítsd a **product** projektbe. Így az Argo CD folyamatosan figyeli: ha valaki kézzel elállít valamit, visszaállítja, és a felületen látod az alkalmazás összes erőforrását, logját és eseményét.

**Előfeltétel: a namespace.** A product projekt cluster-szintű erőforrást, így namespace-t sem hozhat létre; a namespace-eket a platform adja. Új alkalmazáshoz kérd a namespace-t pull requestben: a környezeted `tfvars` fájljában a `product_namespaces` listába kerül (pl. `product_namespaces = ["colors", "<app>"]`). A merge után a platform (az `aks-baseline` chart) létrehozza.

> **GitOps:** a legjobb, ha az Application leírója a környezet Argo CD-repójába kerül (`<projekt>-<env>-argocd-resources`, `apps/<app>.yaml`), ahogy a colors demóalkalmazásé: a gyökér-alkalmazás onnan veszi, és minden változás egy commit. A felületen összekattintott alkalmazás működik, de nincs mögötte verziókezelt leíró. (Az `apps/aks-baseline.yaml` a platformé, azt ne módosítsd: a Terraform felülírja.)

**A) Az Argo CD felületén:** *+ NEW APP* →
- *Application Name*: `<app>`, *Project Name*: **`product`**, *Sync Policy*: *Automatic* (*Prune Resources*, *Self Heal* bekapcsolva); az *Auto-Create Namespace* maradjon kikapcsolva (a namespace-t a platform adja);
- *Source*: a chart (pl. `oci://…` vagy egy Helm-repó) és a verziója;
- *Destination*: *Cluster URL* `https://kubernetes.default.svc`, *Namespace* `<app>`;
- *Helm* → *Values*: a host és az annotáció (lent).

**B) Manifesttel** (`kubectl apply -f app.yaml`, ugyanez kódban tárolható):

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: <app>
  namespace: argocd
  finalizers: [resources-finalizer.argocd.argoproj.io]   # törléskor az erőforrások is törlődnek
spec:
  project: product
  destination:
    server: https://kubernetes.default.svc
    namespace: <app>
  source:
    repoURL: <chart-repó>            # pl. oci://docker.io/ecklm/colors-demo-app
    targetRevision: <verzió>         # pl. 1.0.0
    path: .                          # OCI-forrásnál; Helm-repónál helyette: chart: <név>
    helm:
      valuesObject:
        ingress:
          host: <app>.<projekt>.<env>.vighsandor.az.cubix-pe.hu
          annotations:
            cert-manager.io/cluster-issuer: letsencrypt
  syncPolicy:
    automated: { enabled: true, prune: true, selfHeal: true }
```

> A product projekt nem engedi a platform namespace-eit (`argocd`, `kube-system`, `ingress-controller`, `external-dns`, `cert-manager`) célként, és cluster-szintű erőforrást (namespace-t sem) nem hozhat létre.

Az alkalmazás Ingress-erőforrásán két dolgot kell beállítanod:

1. A **host** a környezeted alzónáján belül legyen: `<app>.<projekt>.<env>.vighsandor.az.cubix-pe.hu`.
2. Az Ingress kapja meg a **`cert-manager.io/cluster-issuer: letsencrypt`** annotációt.

Ezután automatikusan: az **External DNS** 1–2 percen belül létrehozza az A rekordot, a **cert-manager** tanúsítványt kér, és néhány perc múlva az alkalmazás elérhető a `https://<app>.<projekt>.<env>.vighsandor.az.cubix-pe.hu` címen.

> - **Zónán kívüli hosztnév nem működik:** az External DNS figyelmen kívül hagyja.
> - **Az Ingress törlésekor a DNS-rekord is törlődik.**
> - Az `ingress-controller`, `external-dns` és `cert-manager` namespace a platform része, az Argo CD **platform** projektje kezeli: ha módosítod, az Argo CD perceken belül visszaállítja.
> - Egy Argo CD alkalmazást az Argo CD felületén (*DELETE*) vagy az Application törlésével szüntess meg, ne az erőforrásait töröld kézzel: azokat a selfHeal visszaállítaná.

### 3.7 Módosítás, meghosszabbítás, megszüntetés

Mindegyik ugyanúgy megy, mint az igénylés: egy pull request a környezeted `tfvars` fájljára.

| Igény | Mit módosítasz a `terraform/environments/<env>.tfvars`-ban |
|---|---|
| Új csapattag / kilépő tag | sor hozzáadása / törlése a `developers` vagy `readers` térképben |
| Meghosszabbítás | `expires` |
| Más méret | `node_vm_size`, `node_count` (indoklás: `request.size_reason`) |
| Namespace egy új product-alkalmazásnak | `product_namespaces` |
| A colors demóalkalmazás színe | `demo_app_color` (`blue`, `red`, `green`, `yellow`, `orange`, `purple`) |
| Megszüntetés | jelezd a PR-ban „Megszüntetés” típussal; a lebontást én végzem (4.8) |

Új hosztnévhez és saját alkalmazáshoz nem kell pull request: elég egy Argo CD Application a product projektben (3.6).

### 3.8 Kérészéletű környezet a pull requestedhez

Ha a platform kódját (Terraform, chart) módosítod, **nem kell környezetet igényelned** a kipróbálásához: minden pull request (a `platformeng-w3` ágra) kap egyet, és a pipeline a PR-ben szól.

| Mit csinálsz | Mi történik (`Ephemeral environment` workflow) | A PR-ben |
|---|---|---|
| megnyitod a PR-t (a `platformeng-w3` ágra) | a `pr<szám>` környezet létrejön (kb. 15–20 perc) | „elindult”, majd „elkészült” hozzászólás: demó, Argo CD, Argo CD-repó, a chart verziója, csatlakozási parancs |
| új commitot pusholsz | a környezet frissül (az új commit Terraform-kódjával és chartjával) | „elindult” / „elkészült” |
| lezárod a PR-t (merge-dzsel vagy anélkül) | a környezet lebomlik, a workspace-e törlődik | „lebontva” |
| újranyitod a PR-t | újra létrejön | „elindult” / „elkészült” |
| — (minden este 20:07) | az éjszakai takarítás minden `pr<szám>` környezetet lebont | „az éjszakai takarítás lebontotta… a következő commit újra létrehozza” |

- A környezetbe ugyanúgy lépsz be, mint egy stabilba (3.5), a hozzászólásban lévő címekkel és paranccsal. A hozzáférést a közös bemenet adja (`environments/ephemeral/pr.tfvars`: `developers`, `readers`).
- **Ne tegyél bele semmit, amit meg akarsz tartani:** este eltűnik. Ami fontos, az a kódban legyen (a PR-ben).
- Ha másnap is kell: pusholj egy commitot (akár üreset: `git commit --allow-empty -m "PR-környezet újra" && git push`).
- Forkból nyitott PR nem kap környezetet (a fork nem kap Azure-hozzáférést).

---

## 4. Üzemeltetői folyamat: pipeline, Terraform és Argo CD

Ez a fejezet az én futtatókönyvem. Minden lépésnél leírom, mit csinálok, milyen eredményt várok, és miért így döntöttem.

### 4.0 Miért pipeline, és mire figyelek vele?

**Amit nyerek vele (CI/CD):**

- **Automatizáció:** a `plan` és az `apply` nem az én gépemen, nem az én emlékezetemből fut, hanem minden alkalommal ugyanazokkal a lépésekkel.
- **Egységes futtatókörnyezet:** a pipeline mindig tiszta, azonos környezetben fut (eszközverziók, bejelentkezés). A „nálam működik” hibák eltűnnek.
- **Auditálhatóság:** minden infrastruktúra-változáshoz tartozik egy pull request (ki kérte, miért), egy plan (mi fog történni), egy review (ki hagyta jóvá) és egy futási napló (mi történt).
- **Szabályok kikényszerítése:** a ruleset miatt a fő ágra csak olyan változás kerülhet, amelynek a plan-je lefutott; így hibás kódot nem lehet „véletlenül” élesíteni.

**Amire figyelnem kell (a pipeline imperatív eszköz):**

- **A Terraform csak akkor fut, amikor kérjük.** A pipeline nem figyeli folyamatosan a valóságot, ezért nincs automatikus drift-felderítés: egy kézi portálos módosítás csak a következő plan-nél derül ki. Ezért a portálon nem módosítok, és ha driftre gyanakszom, kézzel indítok egy plan-t (*Actions* → *Terraform* → *Run workflow*).
- **Minden műveletre (plan, apply, destroy) nekem kell felkészítenem a pipeline-t**, és a hibakezelés (újrapróbálás, zárolás) is az én dolgom. Ezért külön workflow-ja van a lebontásnak, és a plan/apply vár a state-zárolásra (`-lock-timeout`).
- A „folyamatosan figyelő” Terraform-funkciók (drift detection, automatikus újrapróbálás) fizetős termékben (Terraform Cloud) vannak. **A Kubernetesen belül ezt az 5.0-tól az Argo CD adja** (4.3.1).

**Miért Argo CD a Kubernetesen belül?** A Terraform pipeline push-alapú és alkalmi: csak akkor fut, amikor elindítjuk, és csak a saját Helm-release-ét látja, a release mögötti valódi Kubernetes-erőforrásokat nem. Az Argo CD a clusteren belül fut, és **folyamatosan** összeveti a kívánt állapotot a valóssal:

- **valódi Continuous Deployment:** a változás nem egy pipeline-futáshoz kötött, az Argo CD magától szinkronizál (pull-alapú telepítés);
- **a drift láthatóvá válik:** a felületen erőforrásonként látszik, mi tér el (*OutOfSync*), és mi nem egészséges (*Degraded*);
- **a kívánt állapot kikényszeríthető:** a selfHeal a kézi módosítást visszaállítja;
- **natív Kubernetes-eszközök:** Helm-chartok, sima manifestek, Kustomize; a logok, események és a readiness a felületen elérhetők.

### 4.1 Architektúra

```
 fejlesztő / én                  GitHub (vighsandor/cubixplatformeng)               Azure
 ───────────────                 ───────────────────────────────────               ─────
 ág + pull request  ──►  ruleset a platformeng-w3 ágon
                         (PR kötelező, "Terraform Plan" zöld,
                          az ág naprakész)
                         │
                         ├─ pull_request ─► Terraform Plan (env) ×N ──OIDC──►  github-repos
                         │                  fmt, init, workspace,           managed identity
                         │                  validate, plan -> artifact      (course-baseline)
                         │                                                   │
                         └─ merge (push) ─► Terraform Plan (env) ×N          ├─ Owner az előfizetésen
                                            1. Terraform Apply (sbx) ──────► ├─ Blob Data Contributor a state-en
                                            2. jóváhagyás (environment:      ├─ Groups Administrator (Entra)
                                               promotion), utána
                                               Terraform Apply (többi) ────►│
                                            (pontosan a plan-t alkalmazza)   │
                                                                             ├─ Directory Readers (Entra)
                                                                             ├─ Application Developer (Entra)
                                                                             └─ AKS RBAC Cluster Admin (közvetlenül)
                         TERRAFORM_GITHUB_TOKEN ──► GitHub: <projekt>-<env>-argocd-resources (apps/aks-baseline.yaml, apps/colors.yaml)
                                                                                │       ▲
 AKS (környezetenként)                                                          ▼       │ pull
 ┌───────────────────────────────────────────────────────────────────────────────────────┐
 │ namespace argocd:  Argo CD (module.argocd)   cluster-root-app (module.aks_baseline) ──┘ │
 │                    a repóból: aks-baseline ──► Helm chart: charts/aks-baseline         │
 │                                 │               @ platformeng-w3 (valuesObject a TF-ből)│
 │                                 ├─ AppProject platform, product; product-namespace-ek  │
 │                                 └─ platform: traefik, cert-manager (+ ClusterIssuer),  │
 │                                              external-dns                              │
 │                               colors (product projekt, a „fejlesztőcsapat” fájlja)      │
 │        │ AutoSync + selfHeal, folyamatos összevetés                                     │
 │        ▼                                                                                │
 │ ingress-controller, external-dns, cert-manager, colors ... (a tényleges erőforrások)   │
 └───────────────────────────────────────────────────────────────────────────────────────┘
   böngésző ──► https://argocd.<projekt>.<env>… ──► LOG IN VIA ENTRA ID ──► Entra ID-alkalmazás
                                                     (argocd-server: workload identity, titok nélkül)
```

**A repó felépítése:**

```
.
├── .github/
│   ├── workflows/terraform.yml          # plan pull requestre, apply a fő ágra
│   ├── workflows/terraform-destroy.yml  # egy környezet lebontása kézi indítással
│   ├── workflows/aks-baseline-lint.yml  # a chart ellenőrzése (helm lint, helm unittest, template, negatív teszt)
│   ├── workflows/ephemeral-env.yml      # PR-környezet: létrehozás a PR-re, lebontás a lezárásakor
│   ├── workflows/ephemeral-cleanup.yml  # minden este: minden pr<szám> környezet lebontása
│   ├── actions/terraform-setup, terraform-apply  # közös lépések (bejelentkezés, apply)
│   ├── actions/ephemeral-destroy        # egy pr<szám> környezet lebontása + a workspace törlése
│   └── pull_request_template.md         # rövid leírás + review-lista (A. függelék)
├── terraform/                           # EGY kód minden környezetre (root modul)
│   ├── provider.tf      # backend (state), providerek: azurerm, azuread, helm, time, github
│   ├── common.tf        # közös változók, nevek, tagek, workspace- és névvédelem, az igénylés
│   ├── ephemeral.tf     # a kérészéletű környezet bemenete (pull_request) és címkéi
│   ├── entra.tf         # Entra ID-csoportok és tagjaik (név -> UPN -> object ID)
│   ├── aks.tf           # module "aks" + RBAC-várakozás
│   ├── dns.tf           # module "dns"
│   ├── argocd.tf        # module "argocd"
│   ├── aks-baseline.tf  # module "aks_baseline": a platform chart bemenete (values)
│   ├── demo-app.tf      # colors: a „fejlesztőcsapat” alkalmazása (apps/colors.yaml)
│   ├── outputs.tf
│   ├── modules/         # újrahasznosítható building blockok (bemenet -> erőforrások -> kimenet)
│   │   ├── aks/           # cluster.tf (RG, AKS), network.tf (VNet, alhálózat), identity.tf (cluster-identitás), rbac.tf (jogok a clusteren)
│   │   ├── dns/           # zone.tf (alzóna, NS-delegáció), external-dns.tf (az External DNS identitása, federáció, jog)
│   │   ├── argocd/        # entra.tf (Entra ID-alkalmazás, federated credential), argocd.tf (Argo CD, lebontási várakozás)
│   │   └── aks-baseline/  # repository.tf (Argo CD-repó, apps/aks-baseline.yaml), root-app.tf (gyökér-alkalmazás)
│   └── environments/
│       ├── sbx.tfvars, dev.tfvars, ...  # stabil környezetenként egy fájl = egy igénylés
│       ├── _sablon.tfvars.example       # sablon az új igénylésekhez
│       └── ephemeral/pr.tfvars          # a kérészéletű (pr<szám>) környezetek közös bemenete
├── charts/aks-baseline/ # a platform Helm chartja (lent részletezve)
├── bootstrap/           # egyszeri beállítás (pipeline-identitás, secretek, ruleset)
├── scripts/
│   ├── tf.sh                   # helyi futtatás hibakereséshez
│   ├── jovahagyas.sh           # a sandbox utáni környezetek továbbvitelének jóváhagyása
│   ├── lebontas.sh             # környezetek lebontása a destroy pipeline-nal
│   ├── segedscript-futtatas.sh # a segédscript futtatása, kimenet Markdownba
│   └── argocd-repo-export.sh   # a környezet Argo CD-repójának exportja
├── kimenetek/           # a segédscript kimenete, az Argo CD-repó exportja
└── dokumentacio/        # ez a leírás
```

**A chart** (`charts/aks-baseline`):

```
.
├── Chart.yaml            # aks-baseline 0.2.0 (appVersion: week8-ephemeral-envs)
├── values.yaml           # a bemenet: csak ami környezetenként más
├── values.schema.json    # a bemenet ellenőrzése (kötelező mezők, format: uuid/email/hostname, tiltások)
├── templates/
│   ├── _helpers.tpl          # konvenciók: platform-namespace-ek, címkék, szinkronizálási szabály
│   ├── argocd-projects.yaml  # AppProject: platform, product (fejlesztői szerepkörrel)
│   ├── product-namespaces.yaml
│   ├── traefik.yaml, cert-manager.yaml, external-dns.yaml   # Application-ök
├── tests/*_test.yaml     # helm unittest: mit kell renderelnie, és mit kell elutasítania
└── ci/test-values.yaml   # teszt-bemenet a CI-hoz és a tesztekhez (.github/workflows/aks-baseline-lint.yml)
```

### 4.2 Egyszeri beállítás: a pipeline Azure-identitása és a GitHub repo

Ezt egyszer, a platform indulásakor csinálom meg, a saját fiókommal. Mindkét script újrafuttatható: ami már megvan, azt nem hozza létre újra.

> **Miért script, és nem Terraform?** Ezek az erőforrások (a pipeline identitása, a jogai, a GitHub-beállítások) a környezetek *előfeltételei*, ezért nem lehetnek ugyanabban a Terraform-kódban, amelyet maga a pipeline futtat: egy hibás változtatással a pipeline a saját jogát vonhatná meg. Éles környezetben ezt is Terraform írná le, egy külön, a projekten kívüli „platform-bootstrap” kódban, saját state-tel (az `azurerm`, `azuread` és `github` providerrel). A két újrafuttatható script ennek egy egyszerűbb középútja: ugyanúgy kódban van, és bármikor újrafuttatható.

**1. A pipeline identitása** – `bootstrap/01-azure-github-identity.sh`

```bash
az login
./bootstrap/01-azure-github-identity.sh
```

| Mit hoz létre | Miért |
|---|---|
| `github-repos` managed identity a `course-baseline`-ban | a pipeline ezzel az identitással dolgozik az Azure-ban; nincs jelszava |
| 6 federated credential: a `platformeng-w3` ágra, a pull requestekre és a `promotion` GitHub environmentre (ha egy job environmentben fut, a token subjectje `…:environment:promotion`), mindegyik az új (módosíthatatlan azonosítós: `repo:vighsandor@<id>/cubixplatformeng@<id>:…`) és a régi (`repo:vighsandor/cubixplatformeng:…`) subject-formátumban | a GitHub OIDC-tokenjét az Entra ID csak akkor fogadja el, ha a `sub` mező pontosan egyezik; a GitHub a repó beállításától függően az egyik vagy a másik formát küldi, így mindkettőt felveszem |
| **Owner** az előfizetésen | erőforrásokat hoz létre, és szerepköröket oszt ki (pl. a csoportoknak az AKS-en) |
| **Storage Blob Data Contributor** a `platencbvighsandor` storage accounton | a state olvasása, írása, zárolása (az Owner adat-jogot nem ad) |
| **Groups Administrator** Entra ID-szerepkör | Entra ID-csoportok létrehozása és a tagság kezelése |
| **Directory Readers** Entra ID-szerepkör | a felhasználók kikeresése UPN alapján (`data "azuread_user"`) és a saját service principalja kikeresése |
| **Application Developer** Entra ID-szerepkör (5. hét) | az Argo CD Entra ID-alkalmazásának (app registration) létrehozása. A létrehozó automatikusan tulajdonos lesz, így a federated credentialt is ő kezeli; más alkalmazáshoz nem nyúlhat. Service principal nem kell az Argo CD-hez, így ehhez sem kell több jog |

> Az Azure-szerepkörök (Owner, Blob Data Contributor) és az Entra ID-szerepkörök (Groups Administrator, Directory Readers, Application Developer) két külön világ: az előbbiek az Azure-erőforrásokra, az utóbbiak a címtárra (felhasználók, csoportok) adnak jogot. Az Entra ID-szerepkörök kiosztásához Global Administrator vagy Privileged Role Administrator jog kell.

**2. A GitHub repo** – `bootstrap/02-github-repo.sh` (a `gh` CLI-vel, a repo adminjaként)

```bash
gh auth login
./bootstrap/02-github-repo.sh secrets          # AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID
./bootstrap/02-github-repo.sh default-branch   # a platformeng-w3 legyen az alapértelmezett ág
./bootstrap/02-github-repo.sh environments     # "promotion" environment: kötelező jóváhagyó (én), csak a fő ágról
./bootstrap/02-github-repo.sh github-token     # TERRAFORM_GITHUB_TOKEN: a környezetek Argo CD-repóihoz (6. hét)
# ... az első sikeres pipeline-futás után:
./bootstrap/02-github-repo.sh ruleset
```

- **Secretek:** a három érték azonosító, nem jelszó. Secretként azért tárolom őket, hogy ne kelljen a workflow-ba égetni, és máshol is ugyanígy használható legyen.
- **`TERRAFORM_GITHUB_TOKEN` (6. hét):** a Terraform github providere ezzel hozza létre, írja és lebontáskor törli a környezetek Argo CD-repóit. A GitHub Actions saját `GITHUB_TOKEN`-je erre nem jó, mert csak a futó repóhoz ad jogot, új repót nem hozhat létre. Fine-grained tokent használok, lejárattal: *Repository access: All repositories* (a később létrejövő repókra is kell), *Administration: Read and write* (repó létrehozása, törlése) és *Contents: Read and write* (a leírók commitolása). A script a mentés előtt ellenőrzi, hogy a token érvényes-e. Lejárat előtt ugyanezzel a paranccsal cserélem.
- **`promotion` environment:** a sandbox utáni környezetek apply-ja ebben fut. A GitHub ilyenkor megállítja a jobot, amíg egy kijelölt jóváhagyó (én) jóvá nem hagyja (*Review deployments*), és csak a `platformeng-w3` ágról enged telepíteni. (Privát repónál a kötelező jóváhagyó a GitHub fizetős csomagjaiban érhető el; ingyenes csomagban a sorrend ettől még megmarad.)
- **Alapértelmezett ág:** a kézzel indítható workflow-k (pl. a lebontás) csak az alapértelmezett ágon lévő workflow-fájlból indíthatók, és a pull requestek is ezt kínálják fel célágnak.
- **Ruleset** a `platformeng-w3` ágon (*Settings* → *Rules* → *Rulesets*):

  | Szabály | Beállítás | Miért |
  |---|---|---|
  | Require a pull request before merging | be, 0 kötelező jóváhagyás | közvetlen push tiltva; egyedül dolgozom, ezért jóváhagyást nem várok el, de a PR (plan + napló) kötelező |
  | Require status checks to pass | `Terraform Plan` | csak akkor lehet merge-ölni, ha az `fmt`, a `validate` és a `plan` minden környezetre lefutott |
  | Require branches to be up to date before merging | be | **semi-linear history:** csak a fő ág tetejére épülő ágat lehet merge-ölni, így a plan pontosan arra az állapotra futott, ami a merge után lesz |
  | Block force pushes, Restrict deletions | be | a fő ág története nem írható át és nem törölhető |

  > A kötelező ellenőrzés fix nevű kell legyen, a plan jobok neve viszont környezetenként más (`Terraform Plan (sbx)`, `Terraform Plan (dev)`). Ezért van egy összesítő job, amelynek a neve pontosan `Terraform Plan`, és csak akkor zöld, ha minden környezet plan-je sikeres. Így egy új környezet felvétele után sem kell a rulesetet módosítani.

### 4.3 A kód felépítése

**Egy kód, több környezet: workspace + tfvars.** A 3.0-ban környezetenként külön könyvtár (és duplikált kód) volt. Most egyetlen kód van, a környezetet a **Terraform workspace** választja ki: a backend workspace-enként külön state-blobot használ (`project-x.tfstateenv:sbx`), a bemeneteket pedig a `environments/<env>.tfvars` adja.

```bash
terraform workspace select -or-create dev
terraform plan -var-file=environments/dev.tfvars
```

**Workspace-védelem.** A workspace önmagában veszélyes: a dev változókkal a sandbox workspace-ében futtatva a sandboxot írnám át. Ezt egy előfeltétel (precondition) zárja ki:

```hcl
resource "terraform_data" "workspace_guard" {
  input = var.env_name
  lifecycle {
    precondition {
      condition     = terraform.workspace == var.env_name
      error_message = "A workspace (...) nem egyezik a környezettel (...)."
    }
  }
}
```

**Modulok (7.0): újrahasznosítható building blockok.** A Terraform-kód eddig egyetlen (root) modul volt: minden erőforrás egy névtérben, bármi bárhonnan elérhető. Most a root modul (`terraform/`) csak összeköti a modulokat, a „hús” a `terraform/modules/` alatt van:

| Modul | Mit hoz létre | Fő bemenetek | Kimenetek (ezeken át éri el más) |
|---|---|---|---|
| `aks` | resource group, VNet + alhálózat, cluster-identitás, AKS, a csoportok és a pipeline jogai a clusteren | `resource_basename`, méret, hálózat, `group_role_assignments` | `cluster` (az egész `azurerm_kubernetes_cluster`), `resource_group`, `network` (`vnet`, `node_subnet`) |
| `dns` | DNS resource group, alzóna, NS-delegáció, az External DNS managed identityje + federated credential + *DNS Zone Contributor* | `zone_label`, szülőzóna, `oidc_issuer_url` | `zone`, `resource_group`, `external_dns_identity` |
| `argocd` | Entra ID-alkalmazás + federated credential, Argo CD (Helm), lebontási várakozás | `hostname`, `oidc_issuer_url`, csoport-ID-k (admin, olvasó) | `release` (a `helm_release`), `entra_app` (az `azuread_application`), `url` |
| `aks-baseline` | a környezet Argo CD-repója, `apps/aks-baseline.yaml`, a gyökér-alkalmazás | a chart repója és verziója, `values` | `repository` (a `github_repository`), `apps_dir`, `chart` |

- **Konvenció:** minden modul a `resource_basename`-ből (`<projekt>-<env>`) képzi a neveket, így a modulon belül nincs mit kitalálni, és két környezet nem ütközhet.
- **Az erőforrásnév újrahasználható:** a modulon belül a cluster neve továbbra is `azurerm_kubernetes_cluster.aks`, a címe viszont `module.aks.azurerm_kubernetes_cluster.aks`. Egy második clusterhez elég egy második modulhívás (`module "aks_masik"`).
- **Kimenet = egész objektum (8.0):** a modul nem egyenként adja ki a mezőket (`name`, `host`, `oidc_issuer_url` …), hanem az egész erőforrást (`output "cluster" { value = azurerm_kubernetes_cluster.aks }`), a hívó pedig azt használja belőle, amire szüksége van (`module.aks.cluster.oidc_issuer_url`, `module.aks.cluster.kube_config[0].host`). Egy új igényhez így nem kell a modult módosítani, és a kimenetek listája nem nő mezőnként.
- **Témánként külön fájl a modulon belül (8.0):** ahol a kódban eddig egy „innentől ez valami” megjegyzés választotta el a részeket, ott most külön fájl van (`aks`: `cluster.tf`, `network.tf`, `identity.tf`, `rbac.tf`; `dns`: `zone.tf`, `external-dns.tf`; `argocd`: `entra.tf`, `argocd.tf`; `aks-baseline`: `repository.tf`, `root-app.tf`). A fájl neve megmondja, hol keressem a hálózatot vagy a jogosultságokat.
- **Csak bemenet és kimenet:** egy modul belső erőforrására kívülről nem lehet hivatkozni. Ahol eddig egy erőforrásra vártam (pl. az RBAC-várakozás a szerepkör-hozzárendelésekre), ott most az egész modulra várok (`depends_on = [module.aks]`).
- **Ugyanebben a repóban,** a `modules/` alatt vannak; egy másik projekt git-hivatkozással (`source = "git::https://github.com/…//terraform/modules/aks?ref=<tag>"`) verzióra rögzítve is felhasználhatná őket.
- **Gépi építőkocka, nem kérdőív:** a modulok bemenetei azonosítók és méretek; a felhasználó (a `tfvars`) ugyanazt adja meg, mint eddig, a modulokra bontás neki láthatatlan.

**A Kubernetesen belüli rész is Terraformból indul.** A Helm providerrel a Terraform ugyanabban a futásban, ugyanabból a kódból telepíti az Argo CD-t, és hozza létre az Argo CD Application-öket (4.3.1). Ennek fő előnye, hogy **a Terraform-erőforrások közvetlenül elérhetők**: az External DNS Application values-ába a managed identity Client ID-ja, az Argo CD beállításaiba az Entra ID-alkalmazás és a csoportok azonosítója, a zóna neve és a resource groupok neve közvetlenül az erőforrásokból kerül, nincs kézi másolás vagy sablonkitöltés. (A másik út, a Helm-parancsok a pipeline-ban, azt jelentené, hogy minden Helm-műveletet és -kapcsolót a pipeline-ban újra kellene implementálni.)

- **Bejelentkezés a clusterbe:** az AKS-en nincsenek helyi fiókok, ezért a Helm provider a `kubelogin`-nal kér tokent az Azure CLI bejelentkezéséből (`--login azurecli`). Helyben ez a saját fiókom, a pipeline-ban a `github-repos` identitás; ezért a pipeline identitásának (`platform_admin_service_principals`) cluster-admin jog kell. A pipeline identitása tagja a platform-admins csoportnak, és **közvetlenül is megkapja** az *Azure Kubernetes Service RBAC Cluster Admin* szerepkört (`module.aks.azurerm_role_assignment.admin_service_principals`). Erre azért van szükség, mert a pipeline az AKS-tokent a futás elején kéri, amikor egy új környezet csoportjának még nem tagja. A token `groups` claimjéből így hiányzik a csoport, és a csoporton keresztüli jog csak a következő futásban működne. A közvetlen szerepkör-hozzárendelést az Azure szerveroldalon értékeli ki. Ez a „jogot csak csoport kap” szabály egyetlen, tudatos kivétele, és egy gépi identitásra vonatkozik, nem személyre.
- **Nyers Kubernetes-erőforrás** (a gyökér-alkalmazás): a Helm provider nem tud nyers manifestet telepíteni, a Kubernetes provider pedig a CRD-k miatt nehézkes (a plan-hez már léteznie kellene a CRD-nek), ezért a `bedag/raw` „csomagoló” chartot használom. A ClusterIssuer is így kerül a cert-manager Application második forrásába (az `aks-baseline` chartban).
- **Várakozás az RBAC-ra:** új környezetnél a csoporttagság és az AKS-szerepkör néhány perc alatt lép életbe. A Helm-telepítések egy `time_sleep` (180 s) után indulnak, különben az első futás 403-at kapna.
- **Sorrend:** a Terraform a függőségek alapján rendezi: `module.aks` (cluster, szerepkörök) → várakozás → `module.argocd` → `module.aks_baseline` (repó, `aks-baseline.yaml`, gyökér-alkalmazás). A `module.dns` az AKS-től függ (az External DNS identitása a cluster OIDC-kibocsátóját fogadja el). A clusteren belüli sorrendet már az Argo CD kezeli (4.3.1).

#### 4.3.1 Argo CD, GitOps és az aks-baseline chart (`modules/argocd`, `modules/aks-baseline`, `charts/aks-baseline`)

**Telepítés.** Az Argo CD-t a Terraform `helm_release`-zel telepíti (`argo-cd` chart). A felülete a `https://argocd.<projekt>.<env>.vighsandor.az.cubix-pe.hu` címen érhető el: Ingress (Traefik), DNS-rekord (External DNS) és tanúsítvány (cert-manager) ugyanúgy, mint bármely alkalmazásnál. A TLS-t a Traefik zárja le, ezért az `argocd-server` HTTP-n fut mögötte (`server.insecure`). A Dex nincs telepítve, mert az Argo CD közvetlenül az Entra ID-hoz fordul.

**GitOps: app of apps (6.0).** Egy Argo CD Application is csak egy Kubernetes-erőforrás, így az Argo CD a saját Application-jeit is kezelheti. A Terraform a clusterbe közvetlenül csak a **gyökér-alkalmazást** teszi (`helm_release.root_app` → `cluster-root-app`); ez a környezet GitHub-repójának `apps/` könyvtárát követi. A repóba a Terraform 7.0 óta egyetlen platformleírót commitol: az `aks-baseline` Application-t (`modules/aks-baseline`), amely a platform Helm chartját telepíti; a chart hozza létre a projekteket, a product-namespace-eket és a platformkomponensek Application-jeit (app of apps, két szinten). Mellette a fejlesztőcsapatok alkalmazásai vannak (most: `colors.yaml`).

```
 Terraform (pipeline)                 GitHub                                         AKS (argocd namespace)
 ────────────────────                 ──────                                         ──────────────────────
 module.argocd ─────────────────────────────────────────────────────────────────►  Argo CD
 module.aks_baseline: root_app ─────────────────────────────────────────────────►  cluster-root-app ──────┐
                      aks-baseline.yaml ─► <projekt>-<env>-argocd-resources/apps/ ◄── figyeli (pull) ─────┘
 demo-app.tf:         colors.yaml ───────►   aks-baseline.yaml, colors.yaml                 │ létrehozza
                                                                                            ▼
                                      cubixplatformeng: charts/aks-baseline ◄── aks-baseline (Helm, valuesObject)
                                        (Helm chart)                                        │ létrehozza
                                                                                            ▼
                                                     AppProject platform, product; Namespace colors;
                                                     Application traefik, cert-manager (+ ClusterIssuer), external-dns
                                                                                            ▼
                                                                                       erőforrások
```

- **Miért jó ez?** A környezet Kubernetesen belüli kívánt állapota verziókezelt: minden változás egy commit a repóban (ki, mikor, mit), a történet visszakereshető, és egy `git revert` (a Terraform-repóban, pull requesttel) visszaállítja. Az Argo CD a repót követi (pull-modell), és a clustert folyamatosan hozzá igazítja (continuous reconciliation): ez a négy GitOps-alapelv (deklaratív, verziózott és változtathatatlan, automatikusan húzott, folyamatosan egyeztetett).
- **Egy forrás.** Az `apps/aks-baseline.yaml`-t kizárólag a Terraform írja (a pipeline-ból); kézzel nem módosítom, mert a következő futás visszaírja. A chart bemenete Terraform-értékekből készül (pl. az External DNS identitásának Client ID-ja a `module.dns` kimenetéből), így nem kell semmit kézzel kimásolni.
- **A repó nyilvános.** Titok nincs benne (csak azonosítók), és így az Argo CD-nek nem kell hozzá hitelesítés. A pipeline egy külön tokennel (`TERRAFORM_GITHUB_TOKEN`, 4.2) hozza létre és írja; a GitHub Actions saját tokenje erre nem jó, mert csak a futó repóhoz ad jogot.
- **Sorrend: szinkronizálási hullámok** (`argocd.argoproj.io/sync-wave`): a gyökérben előbb az `aks-baseline` (-1), aztán a fejlesztők alkalmazásai (0); az `aks-baseline`-on belül előbb a projektek (-2), aztán a product-namespace-ek (-1), végül az alkalmazások (0); a cert-manager Application-ön belül a ClusterIssuer a 100-as hullámban jön, amikor a cert-manager CRD-je és webhookja már kész (a hullám csak akkor lép tovább, ha az előző egészséges). A maradékot az újrapróbálás rendezi (pl. a colors Application a `product` projektre vár).
- **A gyökér és az `aks-baseline` a `default` projektben van**, mert a `platform` és a `product` projektet az `aks-baseline` hozza létre, előtte tehát még nem léteznek. A `default` projektben csak ez a kettő van.
- **Biztosítékok** (a GitOps veszélye, hogy ami a gitből eltűnik, az a clusterből is törlődik): az AppProject-eken `Prune=false` (egy véletlenül törölt projektfájl nem viszi magával a projekt összes alkalmazását), a product-namespace-eken `Delete=false` (egy namespace törlése mindent vinne, ami benne van). Terraform-oldalon a `lifecycle { prevent_destroy = true }` lenne a megfelelő biztosíték; ezt nem használom, mert a környezetekben nincs pótolhatatlan adat (stateless alkalmazások, a leírók gitben vannak), és a környezetek lebontása a rendes életciklus része. Egy adatbázist vagy perzisztens tárolót tartalmazó környezetben erre és az Azure resource lockokra is szükség lenne.

**A product-namespace-ek a platformtól.** A product projekt semmilyen cluster-szintű erőforrást nem kezelhet. A `CreateNamespace=true` szinkronopció viszont a namespace-t is az alkalmazás projektjének jogosultságával hozná létre (az Argo CD a létrehozandó namespace-t is a projekt `clusterResourceWhitelist`-jén ellenőrzi), ezért a product-alkalmazások namespace-eit a platform adja: a `product_namespaces` változó az `aks-baseline` chart `projects.product.namespaces` bemenete lesz, és a chart hozza létre őket.

**A platform Helm chartja: `aks-baseline` (7.0).** A platformkomponensek leírása nem a Terraformban van, hanem egy saját Helm chartban, ugyanebben a repóban (`charts/aks-baseline`). Egy Argo CD Application is csak egy Kubernetes-leíró, így Helm-template-ből generálható: a chart Argo CD-projekteket és -Application-öket generál, nem pedig deploymenteket.

- **Miért chart, és miért nem Terraform?** Ez a platform Kubernetesen belüli része, ugyanaz minden környezetben; így Kubernetes-natív módon, egy csomagban, verziózva szállítható. A Terraform csak a környezetfüggő bemenetet adja át (`valuesObject` az `apps/aks-baseline.yaml`-ban), a chart pedig ugyanúgy a gitből jön, mint bármely más alkalmazás.
- **Verzió:** a környezetek a fő ágat követik (`aks_baseline_revision = "platformeng-w3"`): a chart ugyanazzal a pull requestes folyamattal változik, mint a Terraform-kód, és a review-ban a GitHub Actions `helm lint`-je is fut. Ha egy környezetet egy korábbi állapoton kell tartani, a `tfvars`-ában egy tagre (pl. `week7-baseline`) rögzíthető.
- **Irányított szabadság:** a chart bemenete csak az, ami környezetenként tényleg más (a fejlesztők csoportja, a product-namespace-ek, a Let's Encrypt kapcsolattartó, az External DNS azonosítói). Konvenció és nem paraméter: hogy mi van a baseline-ban, a namespace-ek, a chartok verziói, az IngressClass (`traefik`), a ClusterIssuer (`letsencrypt`, HTTP-01), a HTTP → HTTPS átirányítás, az External DNS service accountja (erre szól a federated credential). A Let's Encrypt környezete számolt érték: `prod` környezetben `production`, minden másban `staging` (`aks-baseline.tf`).
- **Ami tilos, az tilos:** a `values.schema.json` ellenőrzi a bemenetet (kötelező mezők, ismeretlen kulcs nem lehet, a product-namespace-ek között nem lehet platform-namespace). **A szabványos formátumokat a JSON Schema `format` kulcsszava ellenőrzi (8.0):** `uuid` (csoport-, tenant-, előfizetés- és client ID), `email` (Let's Encrypt kapcsolattartó), `hostname` (DNS-zóna). Ezek ismerik a szabvány ritkább, de érvényes eseteit is, amelyeket egy kézzel írt reguláris kifejezés kihagyna vagy rosszul engedne át (a Helm 3 a draft-07-es sémán a `format`-ot ki is kényszeríti). Mintát (`pattern`) csak ott használok, ahol nincs szabványos formátum (Kubernetes-namespace-név). Külön `definitions` nincs: minden szabály ott van, ahol használom, mert egyiket sem használom többször. Hibás bemenettel a chart nem renderelődik, és az Argo CD az `aks-baseline` alkalmazáson hibát jelez, mielőtt bármi a clusterbe kerülne.
- **A ClusterIssuer a cert-manager része:** egy Application, két forrással (`sources`): a cert-manager chart és a `bedag/raw` a ClusterIssuerrel. Így a felületen egy helyen látszik, ami összetartozik, és a hullám (100) garantálja, hogy a ClusterIssuer csak a kész cert-manager után jön.
- **Ellenőrzés:** a GitHub Actions (`aks-baseline-lint.yml`) a chart minden változásánál `helm lint`-et, **`helm unittest`-et**, `helm template`-et és egy negatív tesztet futtat (üres bemenettel a chartnak el kell utasítania a renderelést).
- **Egységtesztek (helm unittest, 8.0):** a példa-bemenetek és a kézi próbálgatás helyett a `charts/aks-baseline/tests/*_test.yaml` esetei rögzítik, mit kell a chartnak renderelnie (pl. a product projekt nem kezelhet cluster-szintű erőforrást és nem telepíthet a platform namespace-eibe; a ClusterIssuer a 100-as hullámban jön; `production` környezetben a megbízható ACME-végpont) és mit kell elutasítania (nem UUID csoport, rossz e-mail, nem hosztnév zóna, platform-namespace, ismeretlen kulcs). Egy chartváltozás így nem csak „renderelődik”, hanem bizonyítottan ugyanazt csinálja. Futtatás: `helm unittest charts/aks-baseline`. Élő clusteren pedig a PR saját környezete (4.10) próbálja ki: az a PR commitjának chartját telepíti.

**Minden Application-ön:**

| Beállítás | Érték | Miért |
|---|---|---|
| Projekt | `platform` vagy `product` | csoportosítás és jogosultság: a platformkomponenseket a fejlesztők nem módosíthatják, a product alkalmazások pedig nem nyúlhatnak a platform namespace-eihez |
| AutoSync | `automated: { enabled, prune, selfHeal }` | beavatkozás nélküli szinkron; a kódból eltűnt erőforrást törli (prune), a kézi módosítást visszaállítja (selfHeal) |
| Újrapróbálás | `retry: limit 10, 15 s-tól 5 percig` | az alkalmazások egymásra épülnek (a ClusterIssuer a cert-manager CRD-jére, az Ingress-ek a Traefikre): ami még nem tud szinkronizálni, az magától újrapróbálja |
| Finalizer | `resources-finalizer.argocd.argoproj.io` | az Application törlésekor az Argo CD a létrehozott erőforrásokat is törli; nélküle az erőforrások gazdátlanul a clusterben maradnának |
| `CreateNamespace=true` | a platformkomponenseken | a platformkomponensek cél-namespace-ét az Argo CD hozza létre; a product-alkalmazásokét a platform (lásd fent) |
| `ServerSideApply=true` | Traefik, cert-manager | a nagy CRD-k kliensoldali apply-jal túllépnék az annotáció méretkorlátját |
| `ignoreDifferences` | cert-manager webhook `namespaceSelector` | a Kubernetesben „magasabb erők” (mutating webhookok) utólag kiegészítik az objektumot; enélkül az alkalmazás folyamatosan *OutOfSync* lenne |
| `SkipDryRunOnMissingResource=true` | a ClusterIssuer (erőforrás-annotáció) | a CRD a szinkron elején még nem létezik (ugyanabban a szinkronban jön létre) |

**Terraform-szintű függőség és lebontási sorrend.** A gyökér-alkalmazás függ a repóba írt `aks-baseline.yaml`-tól, a `module.aks_baseline` pedig az egész `module.argocd`-tól (`depends_on`): létrehozáskor a repóban már ott van, amit követnie kell. A lebontásnál is számít a sorrend: a finalizer kétélű fegyver, mert ha az Argo CD előbb tűnik el, mint az Application-ök, a finalizereket senki nem dolgozza fel, és az erőforrások gazdátlanul maradnak. Ezért a lebontás sorrendje: gyökér-alkalmazás (és vele kaszkádban az összes Application és erőforrás) → a repó → 3 perc várakozás (`module.argocd.time_sleep.app_cleanup`) → Argo CD.

**Entra ID-belépés titok nélkül.** A Terraform környezetenként létrehoz egy Entra ID-alkalmazást (`<projekt>-<env>-argocd`):
- visszahívási cím: `https://argocd.<…>/auth/callback` (és a CLI-hez `http://localhost:8085/auth/callback`);
- `groupMembershipClaims = SecurityGroup`: a tokenbe bekerülnek a felhasználó biztonsági csoportjai;
- **titkos kulcs (client secret) nincs**: az `argocd-server` service account workload identityvel igazolja magát az Entra ID felé (`azure.useWorkloadIdentity: true`). Az alkalmazás federated credentialje a cluster OIDC-kibocsátóját és a `system:serviceaccount:argocd:argocd-server` subjectet fogadja el. Nincs lejáró titok, nincs mit forgatni, és a környezet lebontása-újraépítése után sem kell semmit kézzel kimásolni.
- **Service principal (Enterprise application) nem kell:** a bejelentkezéshez az Argo CD csak az alkalmazás azonosítóját (client ID) és a federated credentialt használja. A tenantbeli példányt az Entra ID az első belépéskor magától létrehozza, és az alkalmazással együtt törli. (Az 5. héten a Terraform még létrehozta, de a pipeline jogával nem tudta kezelni; ez a lépés fölösleges volt, ezért kivettem.)
- Az Argo CD RBAC-ja (`policy.csv`) a globális szerepköröket adja (admin, olvasás), a fejlesztők írási joga a product AppProject `developer` szerepkörében van (2.3). A helyi `admin` fiók ki van kapcsolva (`argocd_admin_enabled = false`); vészhelyzetben egy `tfvars`-sorral visszakapcsolható, a jelszava ilyenkor az `argocd-initial-admin-secret` secretben van.

**Átállás futó környezetben (7.0: `migracio.tf`, a 8.0-ban törölve).** A modulba költözött erőforrás címe a state-ben megváltozik (`azurerm_kubernetes_cluster.aks` → `module.aks.azurerm_kubernetes_cluster.aks`). Varázslat nélkül a Terraform a régi címet törölné, az újat létrehozná: egy futó környezetben ez az AKS, a DNS-zóna és az identitások újraépítése lenne (és az új cluster létrehozása a régi néven ütközne is). A `moved` blokkok a state-ben átírják a címet, az Azure-ban semmi nem változik; új (üres state-ű) környezetben nem csinálnak semmit. Az Argo CD-s rész nem költözik, hanem cserélődik: a régi, egyenkénti leírók (projektek, Application-ök) helyére az `aks-baseline.yaml` kerül, és az Argo CD a chartból újra létrehozza ugyanazokat az Application-öket (rövid kiesés a platformkomponenseknél). A 4–6. hét `removed` blokkjait kivettem: azok az erőforrások egyik környezet state-jében sincsenek már. **A 8.0-ban a `migracio.tf`-et is töröltem:** a `moved` blokkok lefutottak (minden környezet state-je már az új címeket tartalmazza), és lefutás után nincs dolguk. Ha a jövőben újra kell ilyen, oda kerül, ahol az érintett erőforrást hívom (pl. `dns.tf`, `argocd.tf`), nem egy központi fájlba, és a lefutása után törlöm.

**Rögzített verziók:** Terraform ≥ 1.7 (a `moved` és a modulok miatt is), `azurerm` 5.3.0, `azuread` 3.9.0, `helm` 3.2.0, `time` 0.14.2, `github` 6.13.0, és minden chart pontos verzióval (Argo CD: `argo-cd` 10.18.2; a platform: `charts/aks-baseline`, benne a komponensek chartjai rögzítve).

**A portálbeállítások Terraform-megfelelői** (a ClickOps-os kiindulópontból):

| ClickOps (portál) | Terraform |
|---|---|
| Pricing tier: Free; Automatic upgrade: Disabled; Node security channel: None | `sku_tier = "Free"`, `automatic_upgrade_channel = null`, `node_os_upgrade_channel = "None"` |
| Node pool `system`, `Standard_D2as_v5`, Manual, 1 node | `node_provisioning_profile { mode = "Manual" }`, `default_node_pool { … }` |
| Azure CNI Overlay, saját VNet, user assigned identity | `network_profile { network_plugin_mode = "overlay" }`, `vnet_subnet_id`, `identity { type = "UserAssigned" }` |
| Entra ID + Azure RBAC, Local accounts: Disabled | `azure_active_directory_role_based_access_control { azure_rbac_enabled = true }`, `local_account_disabled = true` |
| OIDC + Workload Identity | `oidc_issuer_enabled = true`, `workload_identity_enabled = true` |
| „Child of an existing zone” | `azurerm_dns_ns_record.delegation` a szülőzónában |
| `helm upgrade --install …` (Traefik, External DNS, cert-manager) | Argo CD Application-ök az `aks-baseline` chartban (a környezet repójában: `apps/aks-baseline.yaml`) |
| `helm upgrade --install …` (colors) | Argo CD Application a környezet repójában (`apps/colors.yaml`, `github_repository_file.colors`) |
| `kubectl apply -f cluster-issuer.yaml` | a cert-manager Application második forrása (`bedag/raw`) az `aks-baseline` chartban |
| GitHub: *New repository* + fájlok feltöltése | `module.aks_baseline.github_repository.argocd_resources`, `…github_repository_file.aks_baseline`, `github_repository_file.colors` |
| Argo CD felület: *+ NEW APP* (General, Source, Destination, Helm values, Sync Policy) | az Application `spec`-je: `project`, `source`, `destination`, `helm.valuesObject`, `syncPolicy` |
| Entra ID: *App registrations → New registration*, *Token configuration → Add groups claim*, *Federated credentials* | `azuread_application`, `azuread_application_federated_identity_credential` (service principal nem kell) |

### 4.4 A pipeline működése (`.github/workflows/terraform.yml`)

| Esemény | Mi fut | Eredmény |
|---|---|---|
| **pull request** a `platformeng-w3` ágra | `Terraform Plan (<env>)` minden környezetre, majd az összesítő `Terraform Plan` | a PR-on látszik, mit változtatna a merge; a ruleset ennek zöld állapotát várja |
| **push** a `platformeng-w3` ágra (= merge) | újra plan; **1.** `Terraform Apply (sbx)` jóváhagyás nélkül; **2.** ha az sikeres: a többi környezet `Terraform Apply (<env>)` jobja megvárja a jóváhagyást (`promotion` environment), és csak utána fut | a változás először a sandboxon élesedik, a többi környezetben csak ellenőrzés és jóváhagyás után |
| kézi indítás (*Run workflow*) | plan (és a fő ágon apply) | drift-ellenőrzés, újrafuttatás |

**A plan job lépései:** checkout → Azure-bejelentkezés (OIDC) → Terraform és kubelogin telepítése → `terraform fmt -check` → `init` → `workspace select -or-create <env>` → `validate` → `plan -var-file=… -out=tfplan` → a plan összefoglalója a futás *Summary* oldalára → a plan feltöltése artifactként.

**A GitHub-token:** a Terraform github providere a `GITHUB_TOKEN` környezeti változóból olvassa a tokent; ezt a workflow a `TERRAFORM_GITHUB_TOKEN` secretből állítja be (a plan, az apply és a destroy jobban is). A plan így a környezet Argo CD-repójának változását is megmutatja: egy `github_repository_file` változása pontosan az a diff, amit a merge után a repóba commitol.

**Az apply job** letölti **ugyanannak a futásnak** a plan-jét, és pontosan azt alkalmazza (`terraform apply tfplan`), nem számol újat. Így az élesedik, amit a napló mutat. A merge után a plan újra lefut, mert a pull request plan-je a merge előtti állapotra készült.

**Lépcsőzetes élesítés (miért és hogyan).** A `validate` és a `plan` nem szűr ki mindent: egy hibás Helm-érték, egy kvótahiba vagy egy jogosultsági gond csak az apply-nál derül ki. Ezért merge után először csak a sandbox frissül (`apply-first` job). A többi környezet apply-ja (`apply-promote`) csak akkor indul, ha a sandboxé sikeres volt, és akkor is megáll a `promotion` environment jóváhagyásánál. Jóváhagyás előtt megnézem a sandboxot (Argo CD: *Synced* / *Healthy*, a demóalkalmazás válaszol), és csak utána engedem tovább:

```bash
./scripts/jovahagyas.sh          # a fő ág legutóbbi futása; vagy: Actions -> a futás -> Review deployments
```

> - A plan artifact 7 napig marad meg: eddig lehet jóváhagyni. Ha közben újabb merge történt, a régi plan elavult (*Saved plan is stale*): ilyenkor a régi futást nem hagyom jóvá, hanem az újat.
> - Ha egy változás csak egy nem-sandbox környezetet érint (pl. a `dev` meghosszabbítása), a sandbox apply-ja `No changes`, és utána jön a jóváhagyás.
> - A közös lépéseket (bejelentkezés, Terraform és kubelogin telepítése, apply) két composite action tartalmazza (`.github/actions/`), így a plan, a két apply és a destroy job nem ismétli őket.

**Környezetek felderítése:** az első job kilistázza a `terraform/environments/*.tfvars` fájlokat, és ebből lesz a mátrix (külön: a sandbox és „a többi”). **Új környezet = új tfvars fájl**, a workflow-t nem kell módosítani.

**A pull requestek kérészéletű környezetei** egy külön workflow-ban (`ephemeral-env.yml`) épülnek és bomlanak le, a stabil környezetek folyamatától függetlenül (4.10). A `terraform.yml` a PR-környezeteket nem látja (a mátrixa csak az `environments/*.tfvars` fájlokból áll).

**Párhuzamosság és zárolás:** a környezetek egymástól függetlenül, párhuzamosan futnak; egy környezeten egyszerre csak egy apply futhat (`concurrency`), és a plan/apply legfeljebb 10 percig vár a state-zárolásra (`-lock-timeout=10m`).

### 4.5 Egy igénylés kiszolgálása (review → merge → apply)

1. **Beérkezik a pull request.** Ellenőrzöm a `tfvars` `request` blokkját: igénylő, csapat, indoklás, jóváhagyó, és a lejáratot. (A formai ellenőrzést, pl. hogy az indoklás nem üres, a Terraform már a plan-nél elvégzi.)
2. **Kiegészítem, ha kell.** Új környezetnél kiosztom a következő szabad hálózati tartományt, és egy commitot pusholok a PR ágára:

   | Környezet | `vnet_address_space` | `node_subnet_prefix` |
   |---|---|---|
   | `sbx` | `10.224.0.0/12` | `10.224.0.0/24` |
   | `dev` | `10.240.0.0/12` | `10.240.0.0/24` |
   | következő | `10.208.0.0/12` | `10.208.0.0/24` |
   | `pr<szám>` (kérészéletű, közös, fenntartott) | `10.192.0.0/12` | `10.192.0.0/24` |

3. **Kvóta.** *Előfizetés → Usage + quotas*, Sweden Central: *Standard DASv5 Family vCPUs* és *Total Regional vCPUs*. Egy alapértelmezett környezet 2 vCPU. (Az `sbx` és a `dev` együtt pont kitölti a 4 vCPU-s DASv5-kvótát.)
4. **A plan átnézése** (*Checks* → *Terraform Plan (<env>)* → *Summary*):
   - új környezetnél csak `+ create` sorok, a többi környezetnél `No changes`;
   - módosításnál pontosan a kért változás, semmi más (pl. tag-módosítás `~ update in-place`);
   - **csere (`-/+ must be replaced`) esetén megállok**, és kiderítem, miért: az AKS sok beállítása csak újraépítéssel módosítható.
5. **Az ág naprakész?** Ha a fő ág közben továbblépett, a GitHub az *Update branch* gombot kínálja (a ruleset csak naprakész ágat enged merge-ölni). Frissítés után a plan újra lefut.
6. **Merge.** A pipeline először a sandboxot frissíti (`Terraform Apply (sbx)`). Ha az sikeres, és a sandboxban minden rendben, **jóváhagyom a továbbvitelt** (`./scripts/jovahagyas.sh` vagy *Review deployments*), és a `Terraform Apply (<env>)` job létrehozza / módosítja a környezetet.
7. **Ellenőrzés és átadás** (4.6).

### 4.6 Ellenőrzés és átadás

1. Az apply futás *Summary* oldalán a `terraform output`: cluster, DNS-zóna, csoportok, demó URL, Argo CD URL, csatlakozási parancsok.
2. Csatlakozom, és ellenőrzöm a láncot:

   ```bash
   az aks get-credentials -g <projekt>-<env>-aks -n <projekt>-<env> --overwrite-existing
   kubelogin convert-kubeconfig -l azurecli
   kubectl get nodes
   kubectl get pods,ingress -A
   kubectl get clusterissuer,certificate -A
   kubectl get applications,appprojects -n argocd      # cluster-root-app, aks-baseline, traefik, cert-manager, external-dns, colors: Synced, Healthy
   curl -k https://colors.<projekt>.<env>.vighsandor.az.cubix-pe.hu   # <title>Rollouts Demo</title>
   ```

   Végül belépek az Argo CD felületére Entra ID-val (`https://argocd.<projekt>.<env>…`), és megnézem, hogy a `cluster-root-app`, az `aks-baseline` és az alatta lévő alkalmazások *Synced* és *Healthy* állapotúak. A környezet repójában (`terraform output argocd_resources_repo`) látom a leírókat és a commitokat.

3. Átadó üzenet:

   ```text
   Szia <név>!

   Elkészült a(z) <projekt> projekt <env> környezete (PR: #<szám>).

   - Előfizetés: <ELŐFIZETÉS-AZONOSÍTÓ>
   - AKS cluster: <projekt>-<env> (resource group: <projekt>-<env>-aks)
   - DNS-zóna: <projekt>.<env>.vighsandor.az.cubix-pe.hu
     (ezen belül bármilyen hosztnevet használhatsz, a DNS-rekord automatikusan létrejön)
   - Ingress class: traefik, ClusterIssuer: letsencrypt (staging)
   - Csoport, amelynek tagja lettél: <projekt>-<env>-developers (RBAC Writer)
   - Demó: https://colors.<projekt>.<env>.vighsandor.az.cubix-pe.hu
   - Argo CD: https://argocd.<projekt>.<env>.vighsandor.az.cubix-pe.hu (LOG IN VIA ENTRA ID);
     a saját alkalmazásaidat a product projektbe telepítheted

   Csatlakozás:
     az aks get-credentials -g <projekt>-<env>-aks -n <projekt>-<env> --overwrite-existing
     kubelogin convert-kubeconfig -l azurecli

   Lejárat: <dátum>. Módosítás, meghosszabbítás: pull request a környezeted tfvars fájljára.
   ```

### 4.7 Módosítás és drift

- **Minden módosítás pull request** a `tfvars`-ra (tagok, lejárat, méret) vagy a kódra (platformváltozás). A kódváltozás minden környezet plan-jében megjelenik, így látom, hogy melyiket hogyan érinti.
- **Egy változás útja (GitOps):** pull request a Terraform-repóban → plan (a PR-on látszik a környezet Argo CD-repójába kerülő diff) → merge → apply: a Terraform commitolja a leírót a környezet repójába → az Argo CD a következő lekérdezéskor (alapból 3 percenként; a felületen *REFRESH*) észreveszi, és szinkronizál.
- **Visszaállítás:** a hibás változás merge-commitját revertelem, pull requestben: `git revert -m 1 <merge-commit>`. A pipeline ugyanúgy végigviszi, a környezet repójában pedig egy újabb commit jelenik meg, amely visszaállítja az előző állapotot. (A környezet repójában nem írom át a történetet, és kézzel nem commitolok bele.)
- **Példa – a colors demóalkalmazás színe:** `demo_app_color = "red"` a környezet `tfvars`-ában → merge → a `colors.yaml`-ban a `image.tag` `red` lesz → az Argo CD lecseréli a podot → a demóoldal piros. Visszaállítás: a merge-commit revertje.
- **Drift a Kubernetesen belül:** ezt az Argo CD folyamatosan figyeli és a selfHeal automatikusan visszaállítja; a felületen az alkalmazás *History and rollback* és *Events* nézete mutatja, mi történt. Ha egy eltérés jogos (pl. egy mutating webhook miatt), az Application `ignoreDifferences` beállításába kerül (pull request).
- **Drift az Azure-ban** (a Terraform-erőforrásoknál): kézzel indítok egy futást (*Actions* → *Terraform* → *Run workflow*, ág: `platformeng-w3`). A plan megmutatja az eltérést; a fő ágon az apply vissza is állítja a kódban leírt állapotot. Ha az eltérés jogos volt, előbb a kódot igazítom (pull request).

### 4.8 Megszüntetés (lebontás)

A lebontás szándékosan **nem automatikus**, és két lépésből áll:

1. **Lebontás a pipeline-nal:** *Actions* → **Terraform destroy** → *Run workflow* (ág: `platformeng-w3`), `environment`: a környezet neve, `confirm`: még egyszer a neve. A workflow a `terraform destroy`-jal mindent töröl, amit a kód létrehozott: először a gyökér-alkalmazást (a finalizerek miatt vele kaszkádban az összes Application-t és az általuk létrehozott erőforrásokat), 3 perc várakozás után az Argo CD-t, a környezet Argo CD-repóját, az AKS-t, a hálózatot, az identitásokat, a DNS-zónát és a delegációt, valamint az Entra ID-csoportokat, a tagságokat és az Argo CD Entra ID-alkalmazását is. Scriptből: `./scripts/lebontas.sh <env>`.
2. **A környezet kivezetése a kódból:** pull request, amely törli a `terraform/environments/<env>.tfvars` fájlt. Ezt **a lebontás után** kell merge-ölni: ha előbb törlöm a fájlt, a pipeline már nem látja a környezetet, és a lebontást kézzel kellene elvégezni.

> Ha egy környezetre csak átmenetileg nincs szükség (pl. a hétvégére), elég az 1. lépés. Fontos azonban, hogy **a fő ágra kerülő következő merge újra felépíti**, mert a kódban továbbra is benne van; ez a deklaratív működés lényege.

### 4.9 Helyi futtatás (hibakereséshez)

A rendes út a pipeline. Hibakereséshez vagy ha a GitHub nem elérhető, helyben is futtatható, a saját fiókommal:

```bash
az login
gh auth login                   # a github providerhez: a tf.sh a gh CLI tokenjét adja át (GITHUB_TOKEN)
./scripts/tf.sh dev plan        # csak megnéz, nem módosít
./scripts/tf.sh dev apply       # csak vészhelyzetben: megkerüli a review-t
```

### 4.10 Kérészéletű környezetek pull requestenként (8.0)

**Miért (költség).** Egy hosszú életű környezet ára jól látszik a számlán, a várakozásé nem, pedig az is költség: amíg egy fejlesztő egy közös környezetre vár (vagy azt kell visszaállítania egy ismert állapotba), nem dolgozik. A kurzus költségmodelljében (havi 1 000 000 Ft bruttó bér, 6 682 Ft/óra; egy hosszú életű környezet havi 1 845 612 Ft):

| | Havi költség |
|---|---|
| Napi 1 emberóra várakozás (a csapatban összesen) | 200 445 Ft |
| Napi 10 emberóra várakozás | 2 004 454 Ft – **több, mint maga a környezet** |
| Egy hosszú életű környezet (az órája 2 563 Ft) | 1 845 612 Ft |
| Egy PR-környezet, amely 2 órát él (integrációs teszt) | 5 127 Ft – **a hosszú életű 1/360-a** |
| Promóciós modell: dev + staging (a prod 60%-a) + prod + napi 5 emberóra várakozás | 5 062 575 Ft |
| Prod + **613 PR-környezet** (2 óra) + napi 0,5 emberóra várakozás | 5 088 503 Ft |

Vagyis ugyanabból a pénzből, amennyibe a közös dev és staging (és a rájuk várakozás) kerül, havonta több száz pull request kaphat saját, izolált környezetet. Ehhez két dolog kell: hogy a környezet **automatikusan** jöjjön létre és tűnjön el (különben a pazarlás és a kézi munka visszajön), és hogy **ne éljen tovább, mint amíg kell**. A legdrágább környezet az, amelyikre várni kell, a második legdrágább pedig az, amelyik feleslegesen fut.

**A működés:**

```
 pull request (a platformeng-w3 ágra, a repóból, nem forkból)
   │
   ├─ opened / reopened / synchronize ─► Ephemeral environment: apply ──OIDC──► Azure
   │     workspace select -or-create pr<N>                                       pr<N>: AKS, DNS-alzóna,
   │     apply -var-file=environments/ephemeral/pr.tfvars                        Argo CD, Argo CD-repó,
   │           -var env_name=pr<N> -var expires=<holnap>                         Entra ID-csoportok
   │           -var aks_baseline_revision=<a PR commitja>  (+ TF_VAR_pull_request)
   │     ─► hozzászólás a PR-hez: elindult / elkészült (címek) / nem sikerült
   │
   └─ closed (merge vagy anélkül) ─────► Ephemeral environment: destroy
         ha létezik a pr<N> workspace: destroy, majd workspace delete
         ─► hozzászólás: lebontva / nem volt mit lebontani

 minden este 19:07 UTC (20:07 télen) ─► Ephemeral cleanup
   terraform workspace list | ^pr[0-9]+$  ─► mátrix: destroy + workspace delete (pr<N>-enként)
   ─► hozzászólás a PR-hez: az éjszakai takarítás lebontotta (a következő commit újra létrehozza)
```

| Elem | Hol | Mit csinál |
|---|---|---|
| `Ephemeral environment` | `.github/workflows/ephemeral-env.yml` | PR-esemény → létrehozás / frissítés vagy lebontás |
| `Ephemeral cleanup` | `.github/workflows/ephemeral-cleanup.yml` | ütemezve minden este, és kézzel is indítható (egy környezetre is) |
| `ephemeral-destroy` | `.github/actions/ephemeral-destroy` | a közös lebontás: név-ellenőrzés (`^pr[0-9]+$`), destroy, workspace törlése; ha nincs mit, csak jelzi |
| a kérészéletű környezet bemenete | `terraform/environments/ephemeral/pr.tfvars`, `terraform/ephemeral.tf` | közös bemenet; `pull_request` változó, címkék |
| névvédelem | `terraform/common.tf` (`workspace_guard`) | `pr<szám>` = PR-környezet, és csak az |

**Döntéseim:**

- **Ugyanaz a kód, ugyanazok a modulok.** A PR-környezet nem egy „mini” változat: pontosan azt építi fel, amit a merge után az sbx-en kapnék. Ezért mutatja meg a merge előtt azt is, amit a `plan` nem (egy hibás Helm-érték, egy kvóta- vagy jogosultsági hiba, egy chartváltozás hatása).
- **A PR commitja.** A Terraform-kód és az `aks-baseline` chart is a PR head commitjából jön (`aks_baseline_revision` = a commit SHA-ja), így a chart változása is élő clusteren próbálható ki. Lebontáskor is ezt a commitot használom: azt a kódot, amelyik a környezetet felépítette.
- **Nincs külön plan és jóváhagyás.** A környezet a PR-é, más nem használja, és este úgyis eltűnik; a stabil környezetek plan-je (`Terraform Plan`) ettől függetlenül ugyanúgy fut a PR-en, és a ruleset azt várja.
- **Egy workspace = egy PR.** A state a megszokott helyen van (`project-x.tfstateenv:pr21`); lebontás után a workspace-t is törlöm, így a backendben nem marad szemét, és a takarítás listája mindig a valóban élő PR-környezeteket mutatja.
- **Zárolás:** a PR futásai és az éjszakai takarítás ugyanabban a `concurrency` csoportban vannak (`terraform-apply-pr<szám>`): a takarítás nem bont le egy félkész apply alól, a PR lezárása pedig megvárja a futó apply-t (és utána bont).
- **Minden PR kap környezetet, útvonalszűrő nélkül.** Egy `paths` szűrő a dokumentációs PR-eken spórolna, de a szűrő a lezárás (`closed`) eseményére is vonatkozik, és ha az nem indítja el a workflow-t, a környezet lebontás nélkül maradna. Az egyszerű, mindig működő szabályt választottam; ami fölöslegesen épül, azt este a takarítás úgyis eltünteti. Forkból nyitott PR nem kap környezetet (nincs Azure-hozzáférése).
- **Minden este, kivétel nélkül.** A takarítás nem nézi, nyitott-e még a PR: éjszaka senki nem használja, és a következő commit úgyis újra létrehozza. Ez **kényszerít**: a PR-környezetben nem lehet kézzel „összerakni” valamit, mert másnapra eltűnik; ami kell, annak a kódban a helye. A takarítás azt is eltünteti, ami a PR lezárásakor valamiért megmaradt (pl. elbukott lebontás).
- **A lejárat (`expires`) holnap:** a címkében is látszik, hogy a környezet nem él tovább a következő napnál.
- **Kvóta:** egy PR-környezet 2 vCPU (`Standard_D2as_v5`, 1 node); a DASv5-kvóta 4 vCPU, így **az sbx mellett egyszerre egy PR-környezet fér el**. Ha egyszerre több PR-nek kell környezet, kvótaemelés kell (*Usage + quotas*); a bemutatóhoz egymás után nyitom a PR-eket.
- **Láthatóság:** minden futás hozzászól a PR-hez (az elején „elindult”, a végén „elkészült” a címekkel, vagy „nem sikerült” a futás linkjével), így a PR idővonalán végigkövethető a környezet élete: létrejött → frissült → éjszaka lebomlott → újra létrejött → a lezáráskor lebomlott. A futások neve is mutatja a környezetet (`pr21: létrehozás / frissítés (opened)`).

**Szükséges jogok, egyszeri beállítás:** nincs új. A GitHub OIDC-tokenjének subjectje a PR-eseményeknél `…:pull_request`, az ütemezett és a kézi takarításnál `…:ref:refs/heads/platformeng-w3` (az ütemezett workflow mindig az alapértelmezett ágon fut); mindkettőre van federated credential (`01-azure-github-identity.sh`). A PR-hozzászóláshoz a workflow saját tokenje kell (`pull-requests: write`), a környezet Argo CD-repójához a meglévő `TERRAFORM_GITHUB_TOKEN`.

**Kézi beavatkozás (ritkán kell):**

```bash
gh workflow run ephemeral-cleanup.yml --ref platformeng-w3                 # most takarít, mindent
gh workflow run ephemeral-cleanup.yml --ref platformeng-w3 -f environment=pr21   # csak egyet
gh run rerun <futás-azonosító> --failed                                    # egy elbukott PR-futás újra
```

A `terraform-destroy.yml` (4.8) PR-környezetet nem bont: annak `environments/<env>.tfvars` kell; a PR-környezeteké a takarítás.

---

## 5. Hibaelhárítás

| Tünet | Ok | Teendő |
|---|---|---|
| `azure/login`: *AADSTS700213 / AADSTS70021: No matching federated identity record found* | A GitHub OIDC-tokenjének `sub` mezője nem egyezik egyik federated credentiallel sem (más ág, repo-átnevezés, más subject-formátum) | A hibaüzenetben szerepel a kapott subject; vedd fel azt is federated credentialként (`01-azure-github-identity.sh`, vagy a portálon) |
| `azure/login` a `Terraform Apply` jobban: *AADSTS70021 … environment:promotion* | Hiányzik a `promotion` environment federated credentialje | `01-azure-github-identity.sh` újrafuttatása |
| A `Terraform Apply (<env>)` job „Waiting” állapotban áll | A `promotion` environment jóváhagyásra vár (ez a szándékos működés) | `./scripts/jovahagyas.sh`, vagy *Actions* → a futás → *Review deployments* |
| Jóváhagyás után: *Saved plan is stale* | A jóváhagyásig újabb apply futott ugyanarra a környezetre | A régi futást hagyd figyelmen kívül; a legújabb futást hagyd jóvá (vagy *Re-run all jobs*) |
| A plan: *Invalid value for variable … request* | A `request` blokk hiányos (pl. üres indoklás, UPN helyett név) | A hibaüzenet szerint javítsd a `tfvars`-t |
| `terraform init`: *403 AuthorizationPermissionMismatch* | Hiányzik a *Storage Blob Data Contributor* a state storage accountján | `01-azure-github-identity.sh` újrafuttatása, pár perc várakozás |
| `azuread_group`: *Authorization_RequestDenied* | A pipeline identitásának nincs *Groups Administrator* szerepköre | `01-azure-github-identity.sh`; az Entra-szerepkör életbe lépése akár 10–15 perc |
| `data.azuread_user`: *User not found* / *Insufficient privileges* | Rossz UPN a `tfvars`-ban, vagy hiányzik a *Directory Readers* | A UPN ellenőrzése (`az ad user show --id <UPN>`), a szerepkör ellenőrzése |
| `Error acquiring the state lock` | Egy másik futás (pl. egy merge apply-ja) épp ugyanazt a környezetet zárolja | A futás 10 percig vár; ha így is elbukik, *Re-run all jobs* |
| A workspace-védelem hibát ad | A workspace és az `env_name` nem egyezik (pl. elgépelt fájlnév) | A `tfvars` fájl neve, az `env_name` és a workspace legyen azonos |
| `helm_release`: *Unauthorized* / *forbidden* az első futáskor | Az AKS-szerepkör vagy a csoporttagság még nem lépett életbe | *Re-run all jobs* (az új plan már csak a hiányzó részt tartalmazza) |
| `kubectl`: *… is forbidden: User "<object ID>" cannot list … User does not have access to the resource in Azure* egy új környezetben, saját fiókkal | A helyi Azure CLI / kubelogin tokenje az új környezet csoportjainak létrehozása előtt készült, ezért hiányoznak belőle a csoportok | `az logout && az login`; ha ez sem elég: `kubelogin remove-cache-dir` |
| `helm_release`: *… is forbidden: User "<object ID>" cannot … User does not have access to the resource in Azure* új környezet első futásakor | A pipeline AKS-tokenje a futás elején készült, amikor az identitás még nem volt tagja az új platform-admins csoportnak | A pipeline identitása közvetlen szerepkört kap (`module.aks…admin_service_principals`), ezért ez nem fordulhat elő. Régebbi kódnál: *Re-run all jobs*, az új futás tokenje már tartalmazza a csoportot. |
| `kubelogin: executable file not found` | Hiányzik a kubelogin (a pipeline-ban az `azure/use-kubelogin` lépés, helyben a telepítés) | Telepítés |
| `helm_release`: *Kubernetes cluster unreachable … exec: executable kubelogin failed with exit code 1* (az AKS létrehozása után), vagy *AADSTS700024: Client assertion is not within its valid time range* | A GitHub OIDC-tokenje csak néhány percig érvényes. Ha az Azure CLI csak az AKS létrehozása után (10+ perc) kér tokent az AKS scope-ra, a kérés már lejárt tokennel menne. | A workflow a bejelentkezés után rögtön kér egy AKS-tokent (*AKS-token előtöltése* lépés), amely kb. 60–90 percig érvényes. Ha mégis előfordul: *Re-run **all** jobs*, mert a csak az apply-t újrafuttató próbálkozás elavult plan-nel indulna (*Saved plan is stale*). |
| A PR-on a merge gomb szürke: *This branch is out-of-date* | A ruleset csak naprakész ágat enged merge-ölni | *Update branch* a PR-on, utána a plan újra fut |
| A PR-on a `Terraform Plan` ellenőrzés „Expected — Waiting for status” | A workflow nem futott le (pl. a célág nem a `platformeng-w3`) | A PR célága legyen `platformeng-w3`; szükség esetén zárd be és nyisd újra a PR-t |
| `terraform fmt -check` elbukik | Formázási eltérés | Helyben `terraform fmt -recursive terraform/`, commit, push |
| Kvótahiba az apply-ban | Elfogyott a DASv5- vagy a régiós vCPU-kvóta | Kvótaemelés, `node_vm_size` másik családra (arra is kell kvóta), vagy egy nem használt környezet lebontása |
| `azuread_service_principal`: *Failed to patch / Deleting Service Principal … 403 Authorization_RequestDenied* (régebbi kódnál) | Az Application Developer szerepkörrel a pipeline a service principalt nem tudja módosítani vagy törölni | A service principalt nem a Terraform kezeli (`modules/argocd`); a korábban létrehozottat a 7. heti `migracio.tf` `removed` blokkja engedte el |
| `azuread_application`: *Authorization_RequestDenied: Insufficient privileges* | A pipeline identitásának nincs *Application Developer* szerepköre | `01-azure-github-identity.sh` újrafuttatása; az Entra-szerepkör életbe lépése akár 10–15 perc |
| Argo CD belépés: *AADSTS50011: The redirect URI … does not match* | Az Entra ID-alkalmazás visszahívási címe nem egyezik az Argo CD címével | A `terraform plan` mutatja az eltérést; a címet a Terraform állítja (`argocd.tf`) |
| Argo CD belépés: *AADSTS700213 / AADSTS70021* az `argocd-server` logjában | A workload identity federated credential nem egyezik (más namespace / service account, vagy a cluster újraépült más OIDC-kibocsátóval) | `kubectl -n argocd logs deploy/argocd-server`; Terraform-futás (a credential a cluster kibocsátójából jön) |
| Argo CD belépés után üres felület, „no permissions” | A felhasználó nem tagja a környezet egyik csoportjának sem, vagy a tokenben nincs `groups` claim | Csoporttagság a `tfvars`-ban; a tokent a *User Info* oldalon lehet ellenőrizni (az Argo CD felületén bal oldalt) |
| A böngésző / `curl` egy régi IP-címre megy, időtúllépés | Egy korábbi kézi bejegyzés az `/etc/hosts`-ban (ClickOps-időszak) felülírja a DNS-t | `grep cubix /etc/hosts`, a régi sor törlése |
| Az Entra ID az első belépéskor „Need admin approval” üzenetet ad | A tenantban a felhasználói hozzájárulás tiltva van | Egy rendszergazda a portálon: *Enterprise applications → <projekt>-<env>-argocd → Permissions → Grant admin consent* |
| Application: *SyncError … the server could not find the requested resource* / *no matches for kind ClusterIssuer* | A CRD még nem létezik (pl. a cert-manager még települ) | Nincs teendő: a retry néhány percen belül megoldja. Ha 10 próbálkozás után is áll, *SYNC* a felületen |
| Application: *application destination … is not permitted in project* | A cél-namespace vagy a forrásrepó nincs engedélyezve a projektben | product: a platform namespace-ek tiltottak; új forrásrepó a projektbe pull requesttel |
| Application tartósan *OutOfSync*, de minden működik | Egy controller / webhook utólag módosítja az objektumot | Az eltérést a felület *DIFF* nézete mutatja; `ignoreDifferences` az Application-be |
| Egy Application törlése „beragad” (*Deleting*) | A finalizer megvárja, hogy az Argo CD törölje az erőforrásokat; ha az Argo CD már nem fut, senki nem veszi le a finalizert | `kubectl -n argocd patch application <név> --type merge -p '{"metadata":{"finalizers":null}}'` (csak ha az erőforrások valóban törölhetők) |
| `github_repository`: *401 Bad credentials* vagy *GET https://api.github.com/user: 401* | Nincs beállítva vagy lejárt a `TERRAFORM_GITHUB_TOKEN` | `./bootstrap/02-github-repo.sh github-token` (új token) |
| `github_repository`: *403 Resource not accessible by personal access token* | A fine-grained tokennek nincs *Administration: Read and write* joga, vagy nem *All repositories*-ra szól | Új token a 4.2 szerinti jogokkal |
| `github_repository`: *422 name already exists on this account* | Egy korábbi lebontásból megmaradt a környezet repója | A régi repó törlése (`gh repo delete vighsandor/<projekt>-<env>-argocd-resources`), vagy `terraform import` |
| `github_repository_file`: *409 … is at … but expected …* | Valaki kézzel commitolt a környezet repójába | Kézzel nem commitolok bele; *Re-run all jobs* (a Terraform felülírja) |
| A `cluster-root-app` *Unknown* / *ComparisonError: repository not found* | A repó még nem létezik, vagy nem nyilvános | A repó a Terraform-futásban jön létre; `visibility = "public"` |
| Application: *the namespace … is not permitted* vagy *resource :Namespace is not permitted in project product* | Egy product-alkalmazás `CreateNamespace=true`-val akar namespace-t létrehozni | A namespace a `product_namespaces` listába kerül (PR); az alkalmazásból a `CreateNamespace` kikerül |
| Application: *application references project … which does not exist* | A projekt még nem jött létre a repóból (hullám -2) | Nincs teendő: a retry pár percen belül megoldja |
| Az `aks-baseline` Application: *ComparisonError … app path does not exist* / *unable to resolve … to a commit SHA* | A chart még nincs a fő ágon, vagy rossz az `aks_baseline_revision` / `aks_baseline_path` | A chartot hozó PR merge-e után *REFRESH*; a változók ellenőrzése |
| Az `aks-baseline` Application: *values don't meet the specifications of the schema(s)* | A chart bemenete hibás (pl. üres e-mail, platform-namespace a `product_namespaces`-ben) | A hibaüzenet megnevezi a mezőt; javítás a `tfvars`-ban / `aks-baseline.tf`-ben, pull requesttel |
| A plan egy átszervezés (pl. modulokra bontás) után `destroy`-t és `create`-et mutat ugyanarra az erőforrásra (pl. az AKS-re) | Hiányzik vagy hibás a `moved` blokk (a régi címről az újra) | **Ne merge-ölj.** `moved` blokk oda, ahol az erőforrást hívom (pl. `dns.tf`), a lefutása után törlöm; jó esetben a plan `has moved to` sorokat mutat, csere nélkül |
| A PR-en nem indul el az `Ephemeral environment` workflow, vagy a jobjai kimaradnak (*skipped*) | A PR nem a `platformeng-w3` ágra szól, vagy forkból jön | A PR célága legyen `platformeng-w3`; forkból nyitott PR szándékosan nem kap környezetet |
| A PR-környezet apply-ja kvótahibával bukik el (*… exceeds approved Standard DASv5 Family Cores quota*) | Az sbx mellett már fut egy másik PR-környezet (2 + 2 + 2 vCPU > 4) | A másik PR lezárása, vagy `gh workflow run ephemeral-cleanup.yml -f environment=pr<másik>`, majd *Re-run failed jobs*; tartósan: kvótaemelés |
| Az `Ephemeral cleanup` futás: *AADSTS700213 … ref:refs/heads/…* | Az ütemezett / kézi futás nem az alapértelmezett ágon (`platformeng-w3`) indult | Kézi indításkor `--ref platformeng-w3` |
| A plan: *Névkonvenció: a pull request környezete pr<szám> …* | Egy stabil környezet `pr<szám>` nevet kapott, vagy a PR-környezet `env_name`-je nem egyezik a PR számával | Stabil környezetnek más nevet kell adni; a PR-környezet nevét a workflow adja, kézzel nem kell |
| A PR lezárása után megmaradt a `pr<szám>` környezet (a hozzászólás: „a lebontás NEM sikerült”) | A destroy elbukott (pl. egy lezáratlan Azure-művelet, időtúllépés) | Az esti takarítás újrapróbálja; azonnal: `gh workflow run ephemeral-cleanup.yml --ref platformeng-w3 -f environment=pr<szám>` |
| `terraform workspace delete`: *Workspace "pr<szám>" is not empty* | A destroy nem törölt mindent (a state-ben maradt erőforrás) | A takarítás újrafuttatása; ha valami kézzel került a környezetbe, előbb azt kell törölni |
| Helyben: *Module not installed* | Új modul került a kódba, a `.terraform` könyvtár régi | `terraform init` (a pipeline minden futásnál initel) |
| Az apply *already exists – needs to be imported* hibát ad | Egy korábbi (kézi vagy 3. heti) erőforrás maradt meg, pl. egy NS-rekord a szülőzónában vagy egy Entra ID-csoport | A maradvány törlése, vagy `terraform import` |

---

## A. függelék – A pull request sablon

A pull request leírása automatikusan ez a sablon (`.github/pull_request_template.md`). Az igénylés adatai nem itt vannak, hanem a `tfvars` `request` blokkjában (B. függelék): így minden adat egy helyen van, és mindig tudom, hol keressem. A sablon csak egy rövid leírást és a review-listát tartalmazza.

````markdown
<!--
Környezetigénylés / -módosítás / platformváltozás.

Az igénylés MINDEN adata (igénylő, csapat, indoklás, jóváhagyó, lejárat,
tagok, méret) a terraform/environments/<env>.tfvars fájlban van, a `request`
blokkban – itt nem kell megismételni. A Terraform ellenőrzi (validation), és a
plan-ben is látszik (terraform_data.request).
Útmutató: dokumentacio/kornyezetigenyles.md, 3. fejezet.
-->

## Röviden

<!-- Egy-két mondat: mit változtat ez a pull request (pl. "Új dev környezet", "dev meghosszabbítása", "Argo CD bevezetése"). -->

---

### Platform engineer (review)

- [ ] A `Terraform Plan` ellenőrzés zöld, és a plan **csak** a kért környezetet / változást érinti (csere: `-/+` nincs)
- [ ] A `request` blokk kitöltve, az indoklás és a lejárat (max. 3 hónap) rendben
- [ ] Új környezetnél: a `vnet_address_space` / `node_subnet_prefix` szabad, át nem fedő tartomány; a kvóta elég
- [ ] Merge után: a sandbox (`sbx`) apply-ja sikeres, ott minden rendben (Argo CD: *Synced* / *Healthy*)
- [ ] Csak ezután: a továbbvitel jóváhagyva (*Review deployments* / `scripts/jovahagyas.sh`), az apply sikeres
- [ ] Az Argo CD-be Entra ID-val be lehet lépni, átadó üzenet elküldve
- [ ] A PR saját környezete (`pr<szám>`) elkészült (hozzászólás a PR-en), és ott minden működik
````

---

## B. függelék – A környezet tfvars sablonja

`terraform/environments/_sablon.tfvars.example` – a `.example` végződés miatt a pipeline nem tekinti környezetnek.

```hcl
# =============================================================================
# Környezetigénylés – sablon
# Másold le environments/<env>.tfvars néven, töltsd ki, és nyiss vele pull
# requestet (lásd: dokumentacio/kornyezetigenyles.md, 3. fejezet).
# =============================================================================

project_name = "<projekt>"   # kisbetű, szám, kötőjel; max. 15 karakter
env_name     = "<env>"       # = a fájl neve, pl. dev
expires      = "ÉÉÉÉ-HH-NN"  # lejárat, max. 3 hónap

# Az igénylés adatai (kötelező; külön űrlap nincs, minden itt van)
request = {
  requester = "<a te UPN-ed>"                 # az igénylő Entra ID UPN-je
  team      = "<csapat>"
  reason    = "<mire kell a környezet, pár mondatban>"
  approver  = "<költséghely / jóváhagyó vezető>"
  # size_reason = "<csak egyedi méretnél: miért kell nagyobb gép / több node>"
}

# A platform engineer tölti ki (a következő szabad /12):
vnet_address_space = "10.x.0.0/12"
node_subnet_prefix = "10.x.0.0/24"

# Hozzáférés: név => Entra ID UPN (userPrincipalName)
platform_admins = {
  vighsandor = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
}
platform_admin_service_principals = {
  github-actions = "github-repos"
}
developers = {
  # vezeteknev = "upn@tenant.onmicrosoft.com"
}
readers = {
  # vezeteknev = "upn@tenant.onmicrosoft.com"
}

# Opcionális (csak indoklással):
# node_vm_size = "Standard_D2as_v5"
# node_count   = 1
# argocd_admin_enabled = false   # az Argo CD helyi admin fiókja (vészhelyzetre)
# product_namespaces = ["colors"]   # a product-alkalmazások namespace-ei (a platform hozza létre)
# demo_app_color = "blue"           # a colors demóalkalmazás színe
```

Példa: a `sbx` környezet kitöltve (`terraform/environments/sbx.tfvars`):

```hcl
# =============================================================================
# A(z) project-x sbx környezet bemenetei (az igénylés adatai: request)
# Workspace: sbx   –   a fájl neve, az env_name és a workspace neve egyezik
# =============================================================================

project_name = "project-x"
env_name     = "sbx"
expires      = "2027-02-21"

# Az igénylés (a korábbi igénylőlap helyett: minden egy helyen, a Terraform
# ellenőrzi és a state-ben is rögzíti – terraform_data.request)
request = {
  requester = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
  team      = "Project X"
  reason    = "Platform-sandbox: a platformváltozások itt élesednek először, a többi környezet csak ezután, jóváhagyással."
  approver  = "Cubix Platform Engineering kurzus"
}

# Hálózat: környezetenként saját, át nem fedő /12
vnet_address_space = "10.224.0.0/12"
node_subnet_prefix = "10.224.0.0/24"

# Hozzáférés: ember által olvasható név => Entra ID UPN
# (az object ID-t a Terraform keresi ki, lásd entra.tf)
platform_admins = {
  vighsandor = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
}
platform_admin_service_principals = {
  github-actions = "github-repos" # a pipeline identitása: a Helm-telepítéshez kell a cluster-admin jog
}
developers = {
  vighsandor = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
}
readers = {
  vighsandor = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
}
```
