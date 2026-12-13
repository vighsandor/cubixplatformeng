# =============================================================================
# A kérészéletű (pull requestenkénti) környezetek közös bemenetei
#
# Workspace és env_name: pr<szám> – ezt, a lejáratot (expires: holnap) és a
# pull request adatait a pipeline adja (.github/workflows/ephemeral-env.yml).
# Ez a fájl szándékosan alkönyvtárban van: a stabil környezetek listája csak az
# environments/*.tfvars fájlokból áll (terraform.yml), ide nem néz be.
# =============================================================================

project_name = "project-x"

# Az igénylés: a pull request maga. Az igénylő és a jóváhagyó a platformé (a
# PR szerzőjét és címét a pipeline adja hozzá: pull_request).
request = {
  requester = "platformengineer_vighsandor.hu#EXT#@platformengineervighsandor.onmicrosoft.com"
  team      = "Project X"
  reason    = "Kérészéletű környezet egy pull requesthez: a PR megnyitásakor jön létre, lezárásakor és minden este törlődik."
  approver  = "automatikus (pull request)"
}

# Hálózat: a kérészéletű környezetek közös, fenntartott tartománya. A PR-
# környezetek nincsenek összekötve semmivel (nincs peering), ezért egymással
# átfedhetnek; a stabil környezetek /12-jeitől (sbx: 10.224, dev: 10.240,
# következő: 10.208) viszont külön van.
vnet_address_space = "10.192.0.0/12"
node_subnet_prefix = "10.192.0.0/24"

# Hozzáférés: minden PR-környezetben ugyanazok (a fejlesztők egymás
# környezetét is látják; ez szándékos, rövid életű tesztkörnyezetekről van szó)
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

# A colors demóalkalmazás színe a PR-környezetekben
demo_app_color = "orange"
