# -----------------------------------------------------------------------------
# Átállás a 4. heti Helm-telepítésekről az Argo CD-re
#
# Egy már futó környezetben a Terraform nem uninstallálja a korábbi
# helm_release-eket, csak "elengedi" őket (kiveszi a state-ből). Az Argo CD
# Application-ök ugyanazzal a release-névvel ugyanazokat az erőforrásokat
# írják le, így átveszik őket: nincs leállás, nem törlődik a DNS-rekord vagy a
# tanúsítvány. Új környezetben ezek a blokkok nem csinálnak semmit.
# (Terraform >= 1.7)
# -----------------------------------------------------------------------------

removed {
  from = helm_release.traefik
  lifecycle { destroy = false }
}

removed {
  from = helm_release.external_dns
  lifecycle { destroy = false }
}

removed {
  from = helm_release.cert_manager
  lifecycle { destroy = false }
}

removed {
  from = helm_release.cluster_issuer
  lifecycle { destroy = false }
}

removed {
  from = helm_release.demo_app
  lifecycle { destroy = false }
}

# Az Argo CD service principalját a pipeline nem tudja törölni (403), ezért a
# Terraform csak elengedi; az Entra ID az alkalmazással együtt törli (argocd.tf).
removed {
  from = azuread_service_principal.argocd
  lifecycle { destroy = false }
}

# 6. hét: app of apps. A projekteket és az Application-öket már nem a Terraform
# telepíti a clusterbe (helm_release), hanem a környezet GitHub-repójába írja,
# és a gyökér-alkalmazás veszi át őket. A régi Helm-release-eket a Terraform
# nem uninstallálja (az az Application-ök, és a finalizer miatt a mögöttük lévő
# erőforrások törlését jelentené), csak elengedi; az Argo CD a gitből érkező,
# azonos nevű leírókkal átveszi őket.
removed {
  from = helm_release.argocd_projects
  lifecycle { destroy = false }
}

removed {
  from = helm_release.argocd_app
  lifecycle { destroy = false }
}
