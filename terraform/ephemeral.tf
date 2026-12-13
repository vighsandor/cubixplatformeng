# -----------------------------------------------------------------------------
# Kérészéletű (pull requestenkénti) környezetek
#
# Ugyanaz a kód, ugyanazok a modulok, mint a stabil környezeteknél; a
# különbség csak a konvenció és a bemenet:
#   - név: pr<szám> (workspace, env_name, minden erőforrásnév):
#     project-x-pr21-aks, project-x.pr21.vighsandor.az.cubix-pe.hu, ...
#   - bemenet: environments/ephemeral/pr.tfvars (minden PR-környezetnek közös)
#     + a pipeline-tól: env_name, expires (holnap), pull_request, és az
#     aks_baseline_revision (a PR commitja: a PR chartját próbálja ki)
#   - címke: lifecycle = ephemeral, pull_request = #<szám>
# A létrehozás és a lebontás a .github/workflows/ephemeral-env.yml dolga
# (PR megnyitása/frissítése/újranyitása, illetve lezárása), az éjszakai
# takarítás az ephemeral-cleanup.yml-é: az utóbbi a pr<szám> nevű
# workspace-eket keresi, ezért ez a név stabil környezetnek tilos.
# -----------------------------------------------------------------------------

variable "pull_request" {
  description = "A kérészéletű környezet pull requestje (a pipeline adja: TF_VAR_pull_request). Stabil környezetnél null."
  type = object({
    number = number
    url    = optional(string, "")
    author = optional(string, "")
  })
  default = null
}

locals {
  ephemeral = var.pull_request != null

  # A kérészéletű környezetek megkülönböztető címkéi (stabil környezeten nincs
  # ilyen címke, így azokon ez a fájl semmit nem változtat)
  ephemeral_tags = local.ephemeral ? {
    lifecycle    = "ephemeral"
    pull_request = "#${var.pull_request.number}"
  } : {}
}

# A névkonvenció őre a common.tf terraform_data.workspace_guard erőforrásán van
# (második precondition): a pr<szám> név a kérészéletű környezeteké.
