# The built-ins the Agent Skill's evaluation asks an agent to write, chosen by
# build/eval/Select-EvaluationSample.ps1 from Azure/azure-policy at the commit the conversion
# gallery pins (build/gallery/sources.psd1). Each is <Name>.json beside this file.
@{
    Cases = @(
        @{ Name = '0088bc63-6dee-4a9c-9d29-91cfdc848952'; Kind = 'AuditOrDeny'; DisplayName = 'SQL Server Integration Services integration runtimes on Azure Data Factory should be joined to a virtual network' }
        @{ Name = '0191f0f3-c1e5-4891-a2b4-908bb77b3c29'; Kind = 'AuditOrDeny'; DisplayName = 'Storage account should restrict source and destination targets for specified storage account object replication policies.' }
        @{ Name = '028282f7-374f-43c4-ac82-334b82c1ad80'; Kind = 'AuditOrDeny'; DisplayName = 'Webapp Slots should use App Service Environment.' }
        @{ Name = '037eea7a-bd0a-46c5-9a66-03aea78705d3'; Kind = 'AuditOrDeny'; DisplayName = 'Azure AI Services resources should restrict network access' }
        @{ Name = '040732e8-d947-40b8-95d6-854c95024bf8'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Kubernetes Service Private Clusters should be enabled' }
        @{ Name = '04408ca5-aa10-42ce-8536-98955cdddd4c'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Kubernetes Service Clusters should enable node os auto-upgrade' }
        @{ Name = '044985bb-afe1-42cd-8a36-9d5d42424537'; Kind = 'AuditOrDeny'; DisplayName = 'Storage account keys should not be expired' }
        @{ Name = '051cba44-2429-45b9-9649-46cec11c7119'; Kind = 'AuditOrDeny'; DisplayName = 'Azure API for FHIR should use a customer-managed key to encrypt data at rest' }
        @{ Name = '055aa869-bc98-4af8-bafc-23f1ab6ffe2c'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Web Application Firewall should be enabled for Azure Front Door entry-points' }
        @{ Name = '05f397c0-4504-4e68-ae17-80ef283f6a5d'; Kind = 'AuditOrDeny'; DisplayName = 'Public network access on App Configuration should be SecuredByPerimeter' }
        @{ Name = '05f95bb8-8ef8-4cef-8cad-5d30f9912850'; Kind = 'AuditOrDeny'; DisplayName = 'Storage accounts should prevent shared key access (excluding storage accounts managed by Azure Red Hat OpenShift)' }
        @{ Name = '0602787f-9896-402a-a6e1-39ee63ee435e'; Kind = 'AuditOrDeny'; DisplayName = 'Event Hub Namespaces should disable public network access' }
        @{ Name = '0656cf40-485c-427b-b992-703a4ecf4f88'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Managed Grafana workspaces should disable service account' }
        @{ Name = '08a6b96f-576e-47a2-8511-119a212d344d'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Edge Hardware Center devices should have double encryption support enabled' }
        @{ Name = '09aa11bb-87ec-409f-bf0b-49b7c1561a87'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Cache for Redis Enterprise should use customer-managed keys for encrypting disk data' }
        @{ Name = '0a15ec92-a229-4763-bb14-0ea34a568f8d'; Kind = 'AuditOrDeny'; DisplayName = 'Azure Policy Add-on for Kubernetes service (AKS) should be installed and enabled on your clusters' }
        @{ Name = '0a370ff3-6cab-4e85-8995-295fd854c5b8'; Kind = 'AuditOrDeny'; DisplayName = 'SQL servers should use customer-managed keys to encrypt data at rest' }
        @{ Name = '0a914e76-4921-4c19-b460-a2d36003525a'; Kind = 'AuditOrDeny'; DisplayName = 'Audit resource location matches resource group location' }
        @{ Name = '0015ea4d-51ff-4ce3-8d8c-f3f8f0179a56'; Kind = 'AuditIfNotExists'; DisplayName = 'Audit virtual machines without disaster recovery configured' }
        @{ Name = '0049a6b3-a662-4f3e-8635-39cf44ace45a'; Kind = 'AuditIfNotExists'; DisplayName = 'Vulnerability assessment should be enabled on your Synapse workspaces' }
        @{ Name = '009a0c92-f5b4-4776-9b66-4ed2b4775563'; Kind = 'AuditIfNotExists'; DisplayName = 'Private endpoint connections on Batch accounts should be enabled' }
        @{ Name = '013e242c-8828-4970-87b3-ab247555486d'; Kind = 'AuditIfNotExists'; DisplayName = 'Azure Backup should be enabled for Virtual Machines' }
        @{ Name = '0564d078-92f5-4f97-8398-b9f58a51f70b'; Kind = 'AuditIfNotExists'; DisplayName = 'Private endpoint should be enabled for PostgreSQL servers' }
        @{ Name = '057ef27e-665e-4328-8ea3-04b3122bd9fb'; Kind = 'AuditIfNotExists'; DisplayName = 'Resource logs in Azure Data Lake Store should be enabled' }
        @{ Name = '009259b0-12e8-42c9-94e7-7af86aa58d13'; Kind = 'DeployIfNotExists'; DisplayName = 'Configure VMSS created with Shared Image Gallery images to install the Guest Attestation extension' }
        @{ Name = '014664e7-e348-41a3-aeb9-566e4ff6a9df'; Kind = 'DeployIfNotExists'; DisplayName = 'Configure App Service app slots to use the latest TLS version' }
        @{ Name = '080fedce-9d4a-4d07-abf0-9f036afbc9c8'; Kind = 'DeployIfNotExists'; DisplayName = 'Configure Azure Defender for Servers to be disabled for resources (resource level) with the selected tag' }
        @{ Name = '09963c90-6ee7-4215-8d26-1cc660a1682f'; Kind = 'DeployIfNotExists'; DisplayName = 'Create and assign a built-in user-assigned managed identity' }
        @{ Name = '09a1f130-7697-42bc-8d84-8a9ea17e5187'; Kind = 'DeployIfNotExists'; DisplayName = 'Configure Linux Arc-enabled machines to to install AMA for ChangeTracking and Inventory' }
        @{ Name = '0adc5395-9169-4b9b-8687-af838d69410a'; Kind = 'DeployIfNotExists'; DisplayName = 'Configure Azure Arc enabled Kubernetes clusters to install the Azure Policy extension' }
        @{ Name = '04726aae-4e8d-427c-af7d-ecf56d490022'; Kind = 'Modify'; DisplayName = 'Configure Azure Recovery Services vaults to disable public network access' }
        @{ Name = '08b1442b-7789-4130-8506-4f99a97226a7'; Kind = 'Modify'; DisplayName = 'Configure Data Factories to disable public network access' }
        @{ Name = '08cf2974-d178-48a0-b26d-f6b8e555748b'; Kind = 'Modify'; DisplayName = 'Configure Function app slots to only be accessible over HTTPS' }
        @{ Name = '0e07b2e9-6cd9-4c40-9ccb-52817b95133b'; Kind = 'Modify'; DisplayName = 'Modify - Configure Azure File Sync to disable public network access' }
        @{ Name = '0f98368e-36bc-4716-8ac2-8f8067203b63'; Kind = 'Modify'; DisplayName = 'Configure App Service apps to only be accessible over HTTPS' }
        @{ Name = '114eec6e-5e59-4bad-999d-6eceeb39d582'; Kind = 'Modify'; DisplayName = 'Modify - Configure Azure IoT Hubs to disable public network access' }
        @{ Name = '4750c32b-89c0-46af-bfcb-2e4541a818d5'; Kind = 'Append'; DisplayName = 'Azure Cosmos DB key based metadata write access should be disabled' }
        @{ Name = '1d1e7723-ab70-4ce1-a12e-bf6977859d06'; Kind = 'DenyAction'; DisplayName = 'Do not allow delete on App network configuration' }
        @{ Name = 'd349a603-3f16-4a04-88ac-9db1ca4013d1'; Kind = 'DenyAction'; DisplayName = 'Do not allow delete on App Service slot network configuration' }
        @{ Name = '0040d2e5-2779-170d-6a2c-1f5fca353335'; Kind = 'Manual'; DisplayName = 'Restrict location of information processing, storage and services' }
    )
}
