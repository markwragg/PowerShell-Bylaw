# Pods in AKS and Arc-enabled Kubernetes clusters can't share the host's PID or IPC namespace. A
# Kubernetes policy's rule is a Gatekeeper constraint template, here the one Azure's built-in uses,
# at its public URL; the policy picks the clusters, and what in them the constraint applies to.

Policy 'bicep-kubernetes-block-host-namespace' {

    Properties @{
        DisplayName = 'Kubernetes pods must not share the host namespace'
        Description = 'Blocks pods in AKS and Arc-enabled Kubernetes clusters from sharing the host''s process ID or IPC namespace.'
        Category    = 'Kubernetes'
        Version     = '1.0.0'
        Mode        = 'Microsoft.Kubernetes.Data'
    }

    Parameter Effect -AllowedValues Audit, Deny, Disabled -Default Audit
    Parameter ExcludedNamespaces -Type Array -Default 'kube-system', 'gatekeeper-system', 'azure-arc' -Description 'Namespaces the constraint doesn''t apply to.'

    Resource 'Microsoft.ContainerService/managedClusters', 'Microsoft.Kubernetes/connectedClusters'

    Kubernetes @{
        Effect             = (Param Effect)
        TemplateUrl        = 'https://store.policy.core.windows.net/kubernetes/block-host-namespace/v4/template.yaml'
        ApiGroups          = @('')
        Kinds              = @('Pod')
        ExcludedNamespaces = (Param ExcludedNamespaces)
    }
}
