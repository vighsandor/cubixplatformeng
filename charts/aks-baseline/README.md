# aks-baseline

A Project X platform alapcsomagja AKS-re, Helm chartként. Egy környezetbe telepítve az Argo CD-ben létrehozza azt, amiért a platformcsapat felel:

| Mit | Hogyan | Projekt |
|---|---|---|
| Argo CD projektek: `platform`, `product` | `AppProject` (a product projektben a fejlesztők szerepköre) | – |
| A fejlesztők alkalmazásainak namespace-ei | `Namespace` (törlés ellen védve) | – |
| Ingress controller | Application: Traefik `41.2.0`, `ingress-controller` namespace | platform |
| Tanúsítványok | Application: cert-manager `v1.19.4` + `letsencrypt` ClusterIssuer (második forrás) | platform |
| DNS | Application: External DNS `1.20.0` (Azure DNS, workload identity) | platform |

A demóalkalmazás (colors) **nem** része: az a fejlesztőcsapat alkalmazása, a környezet Argo CD-repójába külön kerül.

## Használat

A chartot nem kézzel telepítem: a környezet Terraform-kódja (`terraform/modules/aks-baseline`) egy Argo CD Application-t ír a környezet Argo CD-repójába (`apps/aks-baseline.yaml`), amely ezt a könyvtárat követi a fő ágon, és a környezetfüggő értékeket `valuesObject`-ként adja át:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: aks-baseline
  namespace: argocd
spec:
  project: default
  destination: { server: https://kubernetes.default.svc, namespace: argocd }
  source:
    repoURL: https://github.com/vighsandor/cubixplatformeng.git
    targetRevision: platformeng-w3
    path: charts/aks-baseline
    helm:
      valuesObject:
        projects:
          product:
            developerGroups: ["<Entra ID csoport object ID>"]
            namespaces: ["colors"]
        apps:
          certManager:
            letsencryptContactEmail: platformengineer@vighsandor.hu
          externalDns:
            txtOwnerId: project-x-sbx-vighsandor-az-cubix-pe-hu
            domainFilters: ["project-x.sbx.vighsandor.az.cubix-pe.hu"]
            azure:
              tenantId: "<tenant>"
              subscriptionId: "<subscription>"
              dnsResourceGroupName: project-x-sbx-dns
              workloadIdentityClientId: "<managed identity client ID>"
```

## Paraméterek: irányított szabadság

Csak az a paraméter, ami környezetenként tényleg más. Minden más **konvenció**, és a chartban van rögzítve; ha változik, az egy pull request a chartra.

| Paraméter | Kötelező | Alapérték | Leírás |
|---|---|---|---|
| `autoSync.enabled` / `selfHeal` / `prune` | – | `true` | Az Application-ök automatikus szinkronizálása |
| `projects.product.developerGroups` | igen | – | Entra ID-csoportok (object ID): a product projekt `developer` szerepköre |
| `projects.product.namespaces` | – | `[]` | A fejlesztők namespace-ei (a platform namespace-ei tiltottak) |
| `apps.certManager.letsencryptContactEmail` | igen | – | A Let's Encrypt értesítési címe |
| `apps.certManager.letsencryptEnvironment` | – | `staging` | `staging` vagy `production` (a Terraform a környezet nevéből számolja: csak a `prod` kap production tanúsítványt) |
| `apps.externalDns.txtOwnerId` | igen | – | A TXT-nyilvántartás tulajdonos-azonosítója |
| `apps.externalDns.domainFilters` | igen | – | A kezelt DNS-zóna (zónák) |
| `apps.externalDns.azure.*` | igen | – | `tenantId`, `subscriptionId`, `dnsResourceGroupName`, `workloadIdentityClientId` |

**Konvenció, nem paraméter:** hogy a baseline-ban mi van (Traefik, cert-manager, External DNS – ki sem kapcsolható, mert ez a platform dolga, nem a felhasználóé), a komponensek namespace-ei (`ingress-controller`, `cert-manager`, `external-dns`), a chartok verziói, a `traefik` IngressClass, a `letsencrypt` ClusterIssuer és a HTTP-01 ellenőrzés, a HTTP → HTTPS átirányítás, az External DNS service accountja (`external-dns`, a federated credential erre szól), az újrapróbálási szabály.

**Ami tilos, az tilos:** a `values.schema.json` ellenőrzi a bemenetet: kötelező mezők, ismeretlen kulcs nem lehet, és a product-namespace-ek között nem szerepelhet platform-namespace (`argocd`, `kube-system`, `cert-manager` …). A szabványos formátumokat a JSON Schema `format` kulcsszava ellenőrzi (`uuid`, `email`, `hostname`): ezek a ritkább, de érvényes eseteket is ismerik, amelyeket egy kézzel írt reguláris kifejezés kihagyna. Mintát (`pattern`) csak ott használok, ahol nincs szabványos formátum (Kubernetes-namespace-név, TXT-tulajdonos). Minden szabály ott van leírva, ahol használom (nincs külön `definitions`): a séma így egy helyen olvasható. Hibás bemenettel a chart nem renderelődik, az Argo CD pedig hibát jelez, mielőtt bármi a clusterbe kerülne.

## Szinkronizálási sorrend

| Hullám | Mi | Miért |
|---|---|---|
| `-2` | AppProject-ek (`Prune=false`) | az Application-ök rájuk hivatkoznak |
| `-1` | product-namespace-ek (`Delete=false`, `Prune=false`) | a product projekt nem hozhat létre namespace-t |
| `0` | Traefik, cert-manager, External DNS | |
| `100` (a cert-manager Application-ön belül) | `letsencrypt` ClusterIssuer | a cert-manager CRD-je és webhookja ekkor már kész |

## Fejlesztés

```bash
cd charts/aks-baseline
helm lint . --strict -f ci/test-values.yaml
helm plugin install https://github.com/helm-unittest/helm-unittest.git --version v1.0.3   # egyszer
helm unittest .
helm template aks-baseline . --namespace argocd -f ci/test-values.yaml
```

**Egységtesztek (helm unittest, `tests/*_test.yaml`):** erőforrásonként és összefüggéseikben ellenőrzik a chartot, a kézi próba helyett.

| Fájl | Mit ellenőriz |
|---|---|
| `argocd-projects_test.yaml` | két projekt az `argocd` namespace-ben, hullám és törlésvédelem; a platform projekt cluster-szintű jogai; a product projekt tiltásai (platform-namespace-ek, cluster-szintű erőforrás) és a fejlesztői szerepkör a megadott csoportokkal |
| `product-namespaces_test.yaml` | namespace-enként egy `Namespace`, címke, hullám, `Delete=false`; üres listánál semmi |
| `applications_test.yaml` | a három Application közös szabályai (platform projekt, finalizer, AutoSync, `CreateNamespace`); a Traefik HTTPS-átirányítása; a ClusterIssuer mint második forrás a 100-as hullámban; staging és production ACME-végpont; az External DNS workload identityje és `azure.json`-ja |
| `values-schema_test.yaml` | a séma elutasítja: nem UUID csoportot, üres csoportlistát, platform-namespace-t és érvénytelen nevet product-namespace-ként, rossz e-mailt és Let's Encrypt-környezetet, nem hosztnév zónát, nem UUID Azure-azonosítót, ismeretlen kulcsot |

A `.github/workflows/aks-baseline-lint.yml` (a repó gyökerében) a chart minden változásánál lefuttatja a lintet, az egységteszteket, a renderelést és egy negatív tesztet (üres bemenettel a chartnak el kell utasítania a renderelést).

**Változtatás:** pull request (a `Chart.yaml` `version` mezőjét emelem). A pull request kérészéletű környezete pontosan a PR commitjának chartját telepíti (`aks_baseline_revision` = a PR head commitja), így a chart változása élő clusteren is kipróbálható a merge előtt. Egy stabil környezet egy korábbi állapotra rögzíthető ugyanezzel a változóval (pl. `week7-baseline` tag).
