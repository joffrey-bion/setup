winget install -e --id Kubernetes.kubectl
winget install -e --id Helm.Helm
winget install -e --id DigitalOcean.Doctl

# Krew allows managing kubectl plugins, see https://krew.sigs.k8s.io/
winget install -e --id Kubernetes.krew

# The `krew install krew` might seem weird, but it installs the Krew plugin for k8s (`kubectl-krew`) under `~/.krew/bin`,
# so we can later run `kubectl krew <args>`
krew install krew

# `$HOME\.krew\bin` contains all plugins installed by Krew.
# Adding it to the `PATH` effectively makes them available to `kubectl` as subcommands.
[Environment]::SetEnvironmentVariable("Path", [Environment]::GetEnvironmentVariable("Path", "User") + ";$HOME\.krew\bin", "User")

# Required for JetBrains clusters, and might be useful for others
kubectl krew install oidc-login
