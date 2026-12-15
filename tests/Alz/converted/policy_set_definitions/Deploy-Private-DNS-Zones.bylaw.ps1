# Converted from Deploy-Private-DNS-Zones.alz_policy_set_definition.json by ConvertTo-Bylaw.
Initiative 'Deploy-Private-DNS-Zones' {

    Properties @{
        DisplayName = 'Configure Azure PaaS services to use private DNS zones'
        Description = 'This policy initiative is a group of policies that ensures private endpoints to Azure PaaS services are integrated with Azure Private DNS zones'
        Category    = 'Network'
        Version     = '2.6.2'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AzureAIServicesPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAIServicesPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAcrPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAcrPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureApiManagementPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureApiManagementPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAppPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAppPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAppServicesPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAppServicesPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureArcGuestconfigurationPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureArcGuestconfigurationPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureArcHybridResourceProviderPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureArcHybridResourceProviderPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureArcKubernetesConfigurationPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureArcKubernetesConfigurationPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAsrPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAsrPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAutomationDSCHybridPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAutomationDSCHybridPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureAutomationWebhookPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureAutomationWebhookPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureBatchPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureBatchPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureBotServicePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureBotServicePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureBotServiceTokenPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureBotServiceTokenPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCognitiveSearchPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCognitiveSearchPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCognitiveServicesPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCognitiveServicesPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosCassandraPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosCassandraPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosGremlinPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosGremlinPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosMongoPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosMongoPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosPostgreSQLPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosPostgreSQLPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosSQLPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosSQLPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureCosmosTablePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureCosmosTablePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureDataFactoryPortalPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureDataFactoryPortalPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureDataFactoryPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureDataFactoryPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureDatabricksPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureDatabricksPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureDigitalTwinsPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureDigitalTwinsPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureDiskAccessPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureDiskAccessPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureEventGridDomainsPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureEventGridDomainsPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureEventGridTopicsPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureEventGridTopicsPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureEventHubNamespacePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureEventHubNamespacePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureFilePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureFilePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureHDInsightPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureHDInsightPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureHealthDataServicesDicomPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureHealthDataServicesDicomPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureHealthDataServicesPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureHealthDataServicesPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureIotCentralPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureIotCentralPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureIotDeviceupdatePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureIotDeviceupdatePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureIotHubsPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureIotHubsPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureIotPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureIotPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureKeyVaultPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureKeyVaultPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMachineLearningWorkspacePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMachineLearningWorkspacePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMachineLearningWorkspaceSecondPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMachineLearningWorkspaceSecondPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureManagedGrafanaWorkspacePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureManagedGrafanaWorkspacePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureManagedHSMPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureManagedHSMPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureManagedRedisPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureManagedRedisPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMediaServicesKeyPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMediaServicesKeyPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMediaServicesLivePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMediaServicesLivePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMediaServicesStreamPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMediaServicesStreamPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMigratePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMigratePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMonitorPrivateDnsZoneId1 @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMonitorPrivateDnsZoneId1'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMonitorPrivateDnsZoneId2 @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMonitorPrivateDnsZoneId2'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMonitorPrivateDnsZoneId3 @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMonitorPrivateDnsZoneId3'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMonitorPrivateDnsZoneId4 @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMonitorPrivateDnsZoneId4'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMonitorPrivateDnsZoneId5 @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMonitorPrivateDnsZoneId5'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureMySQLPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureMySQLPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureOpenAIPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureOpenAIPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePostgreSQLPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePostgreSQLPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePowerBIAnalysisPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePowerBIAnalysisPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePowerBIDedicatedPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePowerBIDedicatedPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePowerBIPowerQueryPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePowerBIPowerQueryPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier. Optional: privatelink.prod.powerquery.microsoft.com is not included in the default dnsZoneNames because not every hub module creates it. If you pass zone IDs but don''t create this zone, set this parameter to '''', also in place of the placeholder ID of the Azure Landing Zones Library assignment: the ID of a zone that doesn''t exist makes the Power BI private DNS zone group deployment fail.'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePurviewAccountPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePurviewAccountPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzurePurviewPortalPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azurePurviewPortalPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureRedisCachePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureRedisCachePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureServiceBusNamespacePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureServiceBusNamespacePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSignalRPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSignalRPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSiteRecoveryBackupPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSiteRecoveryBackupPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSiteRecoveryBlobPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSiteRecoveryBlobPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSiteRecoveryQueuePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSiteRecoveryQueuePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSqlServerPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSqlServerPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageBlobPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageBlobPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageBlobSecPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageBlobSecPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageDFSPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageDFSPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageDFSSecPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageDFSSecPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageFilePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageFilePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageQueuePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageQueuePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageQueueSecPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageQueueSecPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageStaticWebPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageStaticWebPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageStaticWebSecPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageStaticWebSecPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageTablePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageTablePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureStorageTableSecondaryPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureStorageTableSecondaryPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSynapseDevPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSynapseDevPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSynapseSQLODPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSynapseSQLODPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureSynapseSQLPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureSynapseSQLPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureVirtualDesktopHostpoolPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureVirtualDesktopHostpoolPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureVirtualDesktopWorkspacePrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureVirtualDesktopWorkspacePrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter AzureWebPrivateDnsZoneId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'azureWebPrivateDnsZoneId'
        Description = 'Private DNS Zone Identifier'
        Metadata    = [ordered]@{ strongType = 'Microsoft.Network/privateDnsZones' }
    }
    Parameter DnsZoneNames @{
        Type        = 'object'
        Default     = [ordered]@{ azureAIServicesPrivateDnsZoneId = 'privatelink.services.ai.azure.com'; azureAcrDataPrivateDnsZoneId = '{regionName}.data.privatelink.azurecr.io'; azureAcrPrivateDnsZoneId = 'privatelink.azurecr.io'; azureApiManagementPrivateDnsZoneId = 'privatelink.azure-api.net'; azureAppPrivateDnsZoneId = 'privatelink.azconfig.io'; azureAppServicesPrivateDnsZoneId = 'privatelink.azurewebsites.net'; azureArcGuestconfigurationPrivateDnsZoneId = 'privatelink.guestconfiguration.azure.com'; azureArcHybridResourceProviderPrivateDnsZoneId = 'privatelink.his.arc.azure.com'; azureArcKubernetesConfigurationPrivateDnsZoneId = 'privatelink.dp.kubernetesconfiguration.azure.com'; azureAsrPrivateDnsZoneId = 'privatelink.siterecovery.windowsazure.com'; azureAutomationDSCHybridPrivateDnsZoneId = 'privatelink.azure-automation.net'; azureAutomationWebhookPrivateDnsZoneId = 'privatelink.azure-automation.net'; azureBatchPrivateDnsZoneId = 'privatelink.batch.azure.com'; azureBotServicePrivateDnsZoneId = 'privatelink.directline.botframework.com'; azureBotServiceTokenPrivateDnsZoneId = 'privatelink.token.botframework.com'; azureCognitiveSearchPrivateDnsZoneId = 'privatelink.search.windows.net'; azureCognitiveServicesPrivateDnsZoneId = 'privatelink.cognitiveservices.azure.com'; azureCosmosCassandraPrivateDnsZoneId = 'privatelink.cassandra.cosmos.azure.com'; azureCosmosGremlinPrivateDnsZoneId = 'privatelink.gremlin.cosmos.azure.com'; azureCosmosMongoPrivateDnsZoneId = 'privatelink.mongo.cosmos.azure.com'; azureCosmosPostgreSQLPrivateDnsZoneId = 'privatelink.postgres.cosmos.azure.com'; azureCosmosSQLPrivateDnsZoneId = 'privatelink.documents.azure.com'; azureCosmosTablePrivateDnsZoneId = 'privatelink.table.cosmos.azure.com'; azureDataExplorerPrivateDnsZoneId = 'privatelink.{regionName}.kusto.windows.net'; azureDataFactoryPortalPrivateDnsZoneId = 'privatelink.adf.azure.com'; azureDataFactoryPrivateDnsZoneId = 'privatelink.datafactory.azure.net'; azureDatabricksPrivateDnsZoneId = 'privatelink.azuredatabricks.net'; azureDigitalTwinsPrivateDnsZoneId = 'privatelink.digitaltwins.azure.net'; azureDiskAccessPrivateDnsZoneId = 'privatelink.blob.core.windows.net'; azureEventGridDomainsPrivateDnsZoneId = 'privatelink.eventgrid.azure.net'; azureEventGridTopicsPrivateDnsZoneId = 'privatelink.eventgrid.azure.net'; azureEventHubNamespacePrivateDnsZoneId = 'privatelink.servicebus.windows.net'; azureFilePrivateDnsZoneId = 'privatelink.afs.azure.net'; azureHDInsightPrivateDnsZoneId = 'privatelink.azurehdinsight.net'; azureHealthDataServicesDicomPrivateDnsZoneId = 'privatelink.dicom.azurehealthcareapis.com'; azureHealthDataServicesPrivateDnsZoneId = 'privatelink.azurehealthcareapis.com'; azureIotCentralPrivateDnsZoneId = 'privatelink.azureiotcentral.com'; azureIotDeviceupdatePrivateDnsZoneId = 'privatelink.azure-devices.net'; azureIotHubsPrivateDnsZoneId = 'privatelink.azure-devices.net'; azureIotPrivateDnsZoneId = 'privatelink.azure-devices-provisioning.net'; azureKeyVaultPrivateDnsZoneId = 'privatelink.vaultcore.azure.net'; azureKubernetesManagementPrivateDnsZoneId = 'privatelink.{regionName}.azmk8s.io'; azureMachineLearningWorkspacePrivateDnsZoneId = 'privatelink.api.azureml.ms'; azureMachineLearningWorkspaceSecondPrivateDnsZoneId = 'privatelink.notebooks.azure.net'; azureManagedGrafanaWorkspacePrivateDnsZoneId = 'privatelink.grafana.azure.com'; azureManagedHSMPrivateDnsZoneId = 'privatelink.managedhsm.azure.net'; azureManagedRedisPrivateDnsZoneId = 'privatelink.redis.azure.net'; azureMediaServicesKeyPrivateDnsZoneId = 'privatelink.media.azure.net'; azureMediaServicesLivePrivateDnsZoneId = 'privatelink.media.azure.net'; azureMediaServicesStreamPrivateDnsZoneId = 'privatelink.media.azure.net'; azureMigratePrivateDnsZoneId = 'privatelink.prod.migration.windowsazure.com'; azureMonitorPrivateDnsZoneId1 = 'privatelink.monitor.azure.com'; azureMonitorPrivateDnsZoneId2 = 'privatelink.oms.opinsights.azure.com'; azureMonitorPrivateDnsZoneId3 = 'privatelink.ods.opinsights.azure.com'; azureMonitorPrivateDnsZoneId4 = 'privatelink.agentsvc.azure-automation.net'; azureMonitorPrivateDnsZoneId5 = 'privatelink.blob.core.windows.net'; azureMySQLPrivateDnsZoneId = 'privatelink.mysql.database.azure.com'; azureOpenAIPrivateDnsZoneId = 'privatelink.openai.azure.com'; azurePostgreSQLPrivateDnsZoneId = 'privatelink.postgres.database.azure.com'; azurePowerBIAnalysisPrivateDnsZoneId = 'privatelink.analysis.windows.net'; azurePowerBIDedicatedPrivateDnsZoneId = 'privatelink.pbidedicated.windows.net'; azurePowerBIPowerQueryPrivateDnsZoneId = ''; azurePurviewAccountPrivateDnsZoneId = 'privatelink.purview.azure.com'; azurePurviewPortalPrivateDnsZoneId = 'privatelink.purviewstudio.azure.com'; azureRedisCachePrivateDnsZoneId = 'privatelink.redis.cache.windows.net'; azureServiceBusNamespacePrivateDnsZoneId = 'privatelink.servicebus.windows.net'; azureSignalRPrivateDnsZoneId = 'privatelink.service.signalr.net'; azureSiteRecoveryBackupPrivateDnsZoneId = 'privatelink.{regionCode}.backup.windowsazure.com'; azureSiteRecoveryBlobPrivateDnsZoneId = 'privatelink.blob.core.windows.net'; azureSiteRecoveryQueuePrivateDnsZoneId = 'privatelink.queue.core.windows.net'; azureSqlServerPrivateDnsZoneId = 'privatelink.database.windows.net'; azureStorageBlobPrivateDnsZoneId = 'privatelink.blob.core.windows.net'; azureStorageBlobSecPrivateDnsZoneId = 'privatelink.blob.core.windows.net'; azureStorageDFSPrivateDnsZoneId = 'privatelink.dfs.core.windows.net'; azureStorageDFSSecPrivateDnsZoneId = 'privatelink.dfs.core.windows.net'; azureStorageFilePrivateDnsZoneId = 'privatelink.file.core.windows.net'; azureStorageQueuePrivateDnsZoneId = 'privatelink.queue.core.windows.net'; azureStorageQueueSecPrivateDnsZoneId = 'privatelink.queue.core.windows.net'; azureStorageStaticWebPrivateDnsZoneId = 'privatelink.web.core.windows.net'; azureStorageStaticWebSecPrivateDnsZoneId = 'privatelink.web.core.windows.net'; azureStorageTablePrivateDnsZoneId = 'privatelink.table.core.windows.net'; azureStorageTableSecondaryPrivateDnsZoneId = 'privatelink.table.core.windows.net'; azureSynapseDevPrivateDnsZoneId = 'privatelink.dev.azuresynapse.net'; azureSynapseSQLODPrivateDnsZoneId = 'privatelink.sql.azuresynapse.net'; azureSynapseSQLPrivateDnsZoneId = 'privatelink.sql.azuresynapse.net'; azureVirtualDesktopHostpoolPrivateDnsZoneId = 'privatelink.wvd.microsoft.com'; azureVirtualDesktopWorkspacePrivateDnsZoneId = 'privatelink.wvd.microsoft.com'; azureWebPrivateDnsZoneId = 'privatelink.webpubsub.azure.com' }
        DisplayName = 'DNS Zone Names'
        Description = 'The list of private DNS zone names to be used for the Azure PaaS services.'
    }
    Parameter DnsZoneRegion @{
        Type        = 'string'
        Default     = 'changeme'
        DisplayName = 'Region'
        Description = 'The region where the private DNS zones are deployed. If this is specified, it will override any individual private DNS zone resource ids specified.'
    }
    Parameter DnsZoneResourceGroupName @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'Resource Group Name'
        Description = 'The resource group where the private DNS zones are deployed. If this is specified, it will override any individual private DNS zone resource ids specified.'
    }
    Parameter DnsZoneResourceType @{
        Type        = 'string'
        Default     = 'Microsoft.Network/privateDnsZones'
        DisplayName = 'Resource Type'
        Description = 'The resource type where the private DNS zones are deployed. If this is specified, it will override any individual private DNS zone resource ids specified.'
    }
    Parameter DnsZoneSubscriptionId @{
        Type        = 'string'
        Default     = ''
        DisplayName = 'Subscription Id'
        Description = 'The subscription id where the private DNS zones are deployed. If this is specified, it will override any individual private DNS zone resource ids specified.'
    }
    Parameter DnzZoneRegionShortNames @{
        Type        = 'object'
        Default     = [ordered]@{ australiacentral = 'acl'; australiacentral2 = 'acl2'; australiaeast = 'ae'; australiasoutheast = 'ase'; austriaeast = 'aue'; belgiumcentral = 'bec'; brazilsouth = 'brs'; brazilsoutheast = 'bse'; canadacentral = 'cnc'; canadaeast = 'cne'; centralindia = 'inc'; centralus = 'cus'; centraluseuap = 'ccy'; changeme = 'changeme'; chilecentral = 'clc'; denmarkeast = 'dke'; eastasia = 'ea'; eastus = 'eus'; eastus2 = 'eus2'; eastus2euap = 'ecy'; eastus3 = 'eus3'; francecentral = 'frc'; francesouth = 'frs'; germanynorth = 'gn'; germanywestcentral = 'gwc'; indiasouthcentral = 'insc'; indonesiacentral = 'idc'; israelcentral = 'ilc'; israelnorthwest = 'iln'; italynorth = 'itn'; japaneast = 'jpe'; japanwest = 'jpw'; jioindiacentral = 'jic'; jioindiawest = 'jiw'; koreacentral = 'krc'; koreasouth = 'krs'; malaysiasouth = 'mys'; malaysiawest = 'myw'; mexicocentral = 'mxc'; newzealandnorth = 'nzn'; northcentralus = 'ncus'; northeastus5 = 'ne5s'; northeurope = 'ne'; norwayeast = 'nwe'; norwaywest = 'nww'; polandcentral = 'plc'; qatarcentral = 'qac'; southafricanorth = 'san'; southafricawest = 'saw'; southcentralus = 'scus'; southcentralus2 = 'usc2'; southeastasia = 'sea'; southeastus = 'use'; southeastus3 = 'use3'; southeastus5 = 'use5'; southindia = 'ins'; southwestus = 'swus'; spaincentral = 'spc'; swedencentral = 'sdc'; swedensouth = 'sds'; switzerlandnorth = 'szn'; switzerlandwest = 'szw'; taiwannorth = 'twn'; taiwannorthwest = 'tnw'; uaecentral = 'uac'; uaenorth = 'uan'; uksouth = 'uks'; ukwest = 'ukw'; usdodcentral = 'udc'; usdodeast = 'ude'; usgovarizona = 'uga'; usgovtexas = 'ugt'; usgovvirginia = 'ugv'; westcentralus = 'wcus'; westeurope = 'we'; westindia = 'inw'; westus = 'wus'; westus2 = 'wus2'; westus3 = 'wus3' }
        DisplayName = 'Region Short Name Mapping'
        Description = 'Mapping of region to private DNS zone resource id. If the region is not specified, the default private DNS zone resource id will be used.'
    }
    Parameter Effect @{
        Type          = 'string'
        AllowedValues = @('DeployIfNotExists', 'Disabled')
        Default       = 'DeployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }
    Parameter Effect1 @{
        Type          = 'string'
        AllowedValues = @('deployIfNotExists', 'Disabled')
        Default       = 'deployIfNotExists'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    PolicyDefinition @{
        Id          = '06695360-db88-47f6-b976-7500d4297475'
        ReferenceId = 'DINE-Private-DNS-Azure-File-Sync'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureFilePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureFilePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '6dd01e4f-1be1-4e80-9d0b-d109e04cb064'
        ReferenceId = 'DINE-Private-DNS-Azure-Automation-Webhook'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAutomationWebhookPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAutomationWebhookPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'Webhook'
        }
    }

    PolicyDefinition @{
        Id          = '6dd01e4f-1be1-4e80-9d0b-d109e04cb064'
        ReferenceId = 'DINE-Private-DNS-Azure-Automation-DSCHybrid'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAutomationDSCHybridPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAutomationDSCHybridPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'DSCAndHybridWorker'
        }
    }

    PolicyDefinition @{
        Id          = 'a63cc0bd-cda4-4178-b705-37dc439d3e0f'
        ReferenceId = 'DINE-Private-DNS-Azure-Cosmos-SQL'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosSQLPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosSQLPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'SQL'
        }
    }

    PolicyDefinition @{
        Id          = 'a63cc0bd-cda4-4178-b705-37dc439d3e0f'
        ReferenceId = 'DINE-Private-DNS-Azure-Cosmos-MongoDB'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosMongoPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosMongoPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'MongoDB'
        }
    }

    PolicyDefinition @{
        Id          = 'a63cc0bd-cda4-4178-b705-37dc439d3e0f'
        ReferenceId = 'DINE-Private-DNS-Azure-Cosmos-Cassandra'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosCassandraPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosCassandraPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'Cassandra'
        }
    }

    PolicyDefinition @{
        Id          = 'a63cc0bd-cda4-4178-b705-37dc439d3e0f'
        ReferenceId = 'DINE-Private-DNS-Azure-Cosmos-Gremlin'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosGremlinPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosGremlinPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'Gremlin'
        }
    }

    PolicyDefinition @{
        Id          = 'a63cc0bd-cda4-4178-b705-37dc439d3e0f'
        ReferenceId = 'DINE-Private-DNS-Azure-Cosmos-Table'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosTablePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosTablePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'Table'
        }
    }

    PolicyDefinition @{
        Id          = '86cd96e1-1745-420d-94d4-d3f2fe415aa4'
        ReferenceId = 'DINE-Private-DNS-Azure-DataFactory'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            listOfGroupIds   = @('dataFactory')
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDataFactoryPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDataFactoryPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '86cd96e1-1745-420d-94d4-d3f2fe415aa4'
        ReferenceId = 'DINE-Private-DNS-Azure-DataFactory-Portal'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            listOfGroupIds   = @('portal')
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDataFactoryPortalPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDataFactoryPortalPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '0eddd7f3-3d9b-4927-a07a-806e8ac9486c'
        ReferenceId = 'DINE-Private-DNS-Azure-Databricks-UI-Api'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'databricks_ui_api'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDatabricksPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDatabricksPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '0eddd7f3-3d9b-4927-a07a-806e8ac9486c'
        ReferenceId = 'DINE-Private-DNS-Azure-Databricks-Browser-AuthN'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'browser_authentication'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDatabricksPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDatabricksPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '43d6e3bd-fc6a-4b44-8b4d-2151d8736a11'
        ReferenceId = 'DINE-Private-DNS-Azure-HDInsight'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'cluster'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureHDInsightPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureHDInsightPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '7590a335-57cf-4c95-babd-ecbc8fafeb1f'
        ReferenceId = 'DINE-Private-DNS-Azure-Migrate'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMigratePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMigratePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '75973700-529f-4de2-b794-fb9b6781b6b0'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Blob'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageBlobPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageBlobPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'd847d34b-9337-4e2d-99a5-767e5ac9c582'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Blob-Sec'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageBlobSecPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageBlobSecPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'bcff79fb-2b0d-47c9-97e5-3023479b00d1'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Queue'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageQueuePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageQueuePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'da9b4ae8-5ddc-48c5-b9c0-25f8abf7a3d6'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Queue-Sec'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageQueueSecPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageQueueSecPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '6df98d03-368a-4438-8730-a93c4d7693d6'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-File'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageFilePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageFilePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '9adab2a5-05ba-4fbd-831a-5bf958d04218'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-StaticWeb'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageStaticWebPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageStaticWebPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'd19ae5f1-b303-4b82-9ca8-7682749faf0c'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-StaticWeb-Sec'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageStaticWebSecPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageStaticWebSecPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '83c6fe0f-2316-444a-99a1-1ecd8a7872ca'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-DFS'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageDFSPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageDFSPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '90bd4cb3-9f59-45f7-a6ca-f69db2726671'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-DFS-Sec'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageDFSSecPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageDFSSecPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '1e5ed725-f16c-478b-bd4b-7bfa2f7940b9'
        ReferenceId = 'DINE-Private-DNS-Azure-Synapse-SQL'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect            = (Param Effect)
            privateDnsZoneId  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSynapseSQLPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSynapseSQLPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            targetSubResource = 'Sql'
        }
    }

    PolicyDefinition @{
        Id          = '1e5ed725-f16c-478b-bd4b-7bfa2f7940b9'
        ReferenceId = 'DINE-Private-DNS-Azure-Synapse-SQL-OnDemand'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect            = (Param Effect)
            privateDnsZoneId  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSynapseSQLODPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSynapseSQLODPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            targetSubResource = 'SqlOnDemand'
        }
    }

    PolicyDefinition @{
        Id          = '1e5ed725-f16c-478b-bd4b-7bfa2f7940b9'
        ReferenceId = 'DINE-Private-DNS-Azure-Synapse-Dev'
        Version     = '2.*.*'
        Parameters  = [ordered]@{
            effect            = (Param Effect)
            privateDnsZoneId  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSynapseDevPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSynapseDevPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            targetSubResource = 'Dev'
        }
    }

    PolicyDefinition @{
        Id          = 'b4a7f6c1-585e-4177-ad5b-c2c93f4bb991'
        ReferenceId = 'DINE-Private-DNS-Azure-MediaServices-Key'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'keydelivery'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMediaServicesKeyPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMediaServicesKeyPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'b4a7f6c1-585e-4177-ad5b-c2c93f4bb991'
        ReferenceId = 'DINE-Private-DNS-Azure-MediaServices-Live'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'liveevent'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMediaServicesLivePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMediaServicesLivePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'b4a7f6c1-585e-4177-ad5b-c2c93f4bb991'
        ReferenceId = 'DINE-Private-DNS-Azure-MediaServices-Stream'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            groupId          = 'streamingendpoint'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMediaServicesStreamPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMediaServicesStreamPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '437914ee-c176-4fff-8986-7e05eb971365'
        ReferenceId = 'DINE-Private-DNS-Azure-Monitor'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect            = (Param Effect)
            privateDnsZoneId1 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMonitorPrivateDnsZoneId1''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMonitorPrivateDnsZoneId1, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneId2 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMonitorPrivateDnsZoneId2''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMonitorPrivateDnsZoneId2, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneId3 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMonitorPrivateDnsZoneId3''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMonitorPrivateDnsZoneId3, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneId4 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMonitorPrivateDnsZoneId4''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMonitorPrivateDnsZoneId4, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneId5 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMonitorPrivateDnsZoneId5''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMonitorPrivateDnsZoneId5, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '0b026355-49cb-467b-8ac4-f777874e175a'
        ReferenceId = 'DINE-Private-DNS-Azure-Web'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureWebPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureWebPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '4ec38ebc-381f-45ee-81a4-acbc4be878f8'
        ReferenceId = 'DINE-Private-DNS-Azure-Batch'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureBatchPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureBatchPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '7a860e27-9ca2-4fc6-822d-c2d248c300df'
        ReferenceId = 'DINE-Private-DNS-Azure-App'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAppPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAppPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '942bd215-1a66-44be-af65-6a1c0318dbe2'
        ReferenceId = 'DINE-Private-DNS-Azure-Site-Recovery'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAsrPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAsrPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'aaa64d2d-2fa3-45e5-b332-0b031b9b30e8'
        ReferenceId = 'DINE-Private-DNS-Azure-IoT'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureIotPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureIotPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'ac673a9a-f77d-4846-b2d8-a57f8e1c01d4'
        ReferenceId = 'DINE-Private-DNS-Azure-KeyVault'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureKeyVaultPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureKeyVaultPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'b0e86710-7fb7-4a6c-a064-32e9b829509e'
        ReferenceId = 'DINE-Private-DNS-Azure-SignalR'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSignalRPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSignalRPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'b318f84a-b872-429b-ac6d-a01b96814452'
        ReferenceId = 'DINE-Private-DNS-Azure-AppServices'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAppServicesPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAppServicesPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'baf19753-7502-405f-8745-370519b20483'
        ReferenceId = 'DINE-Private-DNS-Azure-EventGridTopics'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect1)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureEventGridTopicsPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureEventGridTopicsPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'bc05b96c-0b36-4ca9-82f0-5c53f96ce05a'
        ReferenceId = 'DINE-Private-DNS-Azure-DiskAccess'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDiskAccessPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDiskAccessPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-CognitiveServices'
        ReferenceId = 'DINE-Private-DNS-Azure-CognitiveServices'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                     = (Param Effect)
            privateDnsZoneId           = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCognitiveServicesPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCognitiveServicesPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneIdAIServices = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAIServicesPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureAIServicesPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAIServicesPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneIdOpenAI     = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureOpenAIPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureOpenAIPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureOpenAIPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
        }
    }

    PolicyDefinition @{
        Id          = 'c99ce9c1-ced7-4c3e-aca0-10e69ce0cb02'
        ReferenceId = 'DINE-Private-DNS-Azure-IoTHubs'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect1)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureIotHubsPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureIotHubsPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'd389df0a-e0d7-4607-833c-75a6fdac2c2d'
        ReferenceId = 'DINE-Private-DNS-Azure-EventGridDomains'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect1)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureEventGridDomainsPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureEventGridDomainsPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'e016b22b-e0eb-436d-8fd7-160c4eaed6e2'
        ReferenceId = 'DINE-Private-DNS-Azure-RedisCache'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureRedisCachePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureRedisCachePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '7473e756-98d9-4d10-9a22-8101ef32cd74'
        ReferenceId = 'DINE-Private-DNS-Azure-ManagedRedis'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureManagedRedisPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureManagedRedisPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'e9585a95-5b8c-4d03-b193-dc7eb5ac4c32'
        ReferenceId = 'DINE-Private-DNS-Azure-ACR'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureAcrPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureAcrPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'ed66d4f5-8220-45dc-ab4a-20d1749c74e6'
        ReferenceId = 'DINE-Private-DNS-Azure-EventHubNamespace'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureEventHubNamespacePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureEventHubNamespacePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'ee40564d-486e-4f68-a5ca-7a621edae0fb'
        ReferenceId = 'DINE-Private-DNS-Azure-MachineLearningWorkspace'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMachineLearningWorkspacePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMachineLearningWorkspacePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            secondPrivateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMachineLearningWorkspaceSecondPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMachineLearningWorkspaceSecondPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'f0fcf93c-c063-4071-9668-c47474bd3564'
        ReferenceId = 'DINE-Private-DNS-Azure-ServiceBusNamespace'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureServiceBusNamespacePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureServiceBusNamespacePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'fbc14a67-53e4-4932-abcc-2049c6706009'
        ReferenceId = 'DINE-Private-DNS-Azure-CognitiveSearch'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCognitiveSearchPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCognitiveSearchPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '6a4e6f44-f2af-4082-9702-033c9e88b9f8'
        ReferenceId = 'DINE-Private-DNS-Azure-BotService'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureBotServicePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureBotServicePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '6a4e6f44-f2af-4082-9702-033c9e88b9f8'
        ReferenceId = 'DINE-Private-DNS-Azure-BotService-Token'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureBotServiceTokenPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureBotServiceTokenPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureBotServiceTokenPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureBotServiceTokenPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureBotServiceTokenPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateEndpointGroupId = 'Token'
        }
    }

    PolicyDefinition @{
        Id          = '4c8537f8-cd1b-49ec-b704-18e82a42fd58'
        ReferenceId = 'DINE-Private-DNS-Azure-ManagedGrafanaWorkspace'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureManagedGrafanaWorkspacePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureManagedGrafanaWorkspacePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '9427df23-0f42-4e1e-bf99-a6133d841c4a'
        ReferenceId = 'DINE-Private-DNS-Azure-VirtualDesktopHostpool'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureVirtualDesktopHostpoolPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureVirtualDesktopHostpoolPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'connection'
        }
    }

    PolicyDefinition @{
        Id          = '34804460-d88b-4922-a7ca-537165e060ed'
        ReferenceId = 'DINE-Private-DNS-Azure-VirtualDesktopWorkspace'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                 = (Param Effect)
            privateDnsZoneId       = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureVirtualDesktopWorkspacePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureVirtualDesktopWorkspacePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateEndpointGroupId = 'feed'
        }
    }

    PolicyDefinition @{
        Id          = 'a222b93a-e6c2-4c01-817f-21e092455b2a'
        ReferenceId = 'DINE-Private-DNS-Azure-IoTDeviceupdate'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureIotDeviceupdatePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureIotDeviceupdatePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '55c4db33-97b0-437b-8469-c4f4498f5df9'
        ReferenceId = 'DINE-Private-DNS-Azure-Arc'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect                                     = (Param Effect)
            privateDnsZoneIDForGuestConfiguration      = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureArcGuestconfigurationPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureArcGuestconfigurationPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneIDForHybridResourceProvider  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureArcHybridResourceProviderPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureArcHybridResourceProviderPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            privateDnsZoneIDForKubernetesConfiguration = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureArcKubernetesConfigurationPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureArcKubernetesConfigurationPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'd627d7c6-ded5-481a-8f2e-7e16b1e6faf6'
        ReferenceId = 'DINE-Private-DNS-Azure-IoTCentral'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureIotCentralPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureIotCentralPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '028bbd88-e9b5-461f-9424-a1b63a7bee1a'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Table'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageTablePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageTablePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'c1d634a5-f73d-4cdd-889f-2cc7006eb47f'
        ReferenceId = 'DINE-Private-DNS-Azure-Storage-Table-Secondary'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Param Effect)
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureStorageTableSecondaryPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureStorageTableSecondaryPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = 'af783da1-4ad1-42be-800d-d19c70038820'
        ReferenceId = 'DINE-Private-DNS-Azure-Site-Recovery-Backup'
        Version     = '1.*.*-preview'
        Parameters  = [ordered]@{
            effect                  = (Param Effect)
            'privateDnsZone-Backup' = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSiteRecoveryBackupPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSiteRecoveryBackupPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            'privateDnsZone-Blob'   = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSiteRecoveryBlobPrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSiteRecoveryBlobPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
            'privateDnsZone-Queue'  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSiteRecoveryQueuePrivateDnsZoneId''), format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSiteRecoveryQueuePrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')])))]')
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-SqlServer'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSqlServerPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureSqlServerPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'sqlServer'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureSqlServerPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureSqlServerPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureSqlServerPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.Sql/servers'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-ApiManagement'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureApiManagementPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureApiManagementPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'Gateway'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureApiManagementPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureApiManagementPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureApiManagementPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.ApiManagement/service'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-MySQL'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMySQLPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureMySQLPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'mysqlServer'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureMySQLPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureMySQLPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureMySQLPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.DBforMySQL/flexibleServers'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-PostgreSQL'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePostgreSQLPrivateDnsZoneId''), parameters(''dnsZoneNames'').azurePostgreSQLPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'postgresqlServer'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePostgreSQLPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePostgreSQLPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePostgreSQLPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.DBforPostgreSQL/flexibleServers'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-CosmosPostgreSQL'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosPostgreSQLPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureCosmosPostgreSQLPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'coordinator'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureCosmosPostgreSQLPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureCosmosPostgreSQLPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureCosmosPostgreSQLPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.DBforPostgreSQL/serverGroupsv2'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-DigitalTwins'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDigitalTwinsPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureDigitalTwinsPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'API'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureDigitalTwinsPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureDigitalTwinsPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureDigitalTwinsPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.DigitalTwins/digitalTwinsInstances'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-ManagedHSM'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureManagedHSMPrivateDnsZoneId''), parameters(''dnsZoneNames'').azureManagedHSMPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'managedhsm'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureManagedHSMPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureManagedHSMPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureManagedHSMPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.KeyVault/managedHSMs'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-Purview-Account'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePurviewAccountPrivateDnsZoneId''), parameters(''dnsZoneNames'').azurePurviewAccountPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'account'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePurviewAccountPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePurviewAccountPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePurviewAccountPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.Purview/accounts'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic'
        ReferenceId = 'DINE-Private-DNS-Azure-Purview-Portal'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect           = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePurviewPortalPrivateDnsZoneId''), parameters(''dnsZoneNames'').azurePurviewPortalPrivateDnsZoneId)), ''Disabled'', parameters(''effect''))]')
            groupId          = 'portal'
            location         = '*'
            privateDnsZoneId = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePurviewPortalPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePurviewPortalPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePurviewPortalPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            resourceType     = 'Microsoft.Purview/accounts'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic-MultiZone'
        ReferenceId = 'DINE-Private-DNS-Azure-HealthDataServices'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect            = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), concat(parameters(''azureHealthDataServicesPrivateDnsZoneId''), parameters(''azureHealthDataServicesDicomPrivateDnsZoneId'')), concat(parameters(''dnsZoneNames'').azureHealthDataServicesPrivateDnsZoneId, parameters(''dnsZoneNames'').azureHealthDataServicesDicomPrivateDnsZoneId))), ''Disabled'', parameters(''effect''))]')
            groupId           = 'healthcareworkspace'
            location          = '*'
            privateDnsZoneId  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureHealthDataServicesPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureHealthDataServicesPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureHealthDataServicesPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneId2 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azureHealthDataServicesDicomPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azureHealthDataServicesDicomPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azureHealthDataServicesDicomPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneId3 = (Arm '['''']')
            privateDnsZoneId4 = (Arm '['''']')
            resourceType      = 'Microsoft.HealthcareApis/workspaces'
        }
    }

    PolicyDefinition @{
        Id          = '/providers/Microsoft.Management/managementGroups/contoso/providers/Microsoft.Authorization/policyDefinitions/Deploy-Private-DNS-Generic-MultiZone'
        ReferenceId = 'DINE-Private-DNS-Azure-PowerBI'
        Version     = '1.*.*'
        Parameters  = [ordered]@{
            effect            = (Arm '[if(empty(if(equals(parameters(''dnsZoneSubscriptionId''), ''''), concat(parameters(''azurePowerBIAnalysisPrivateDnsZoneId''), parameters(''azurePowerBIDedicatedPrivateDnsZoneId''), parameters(''azurePowerBIPowerQueryPrivateDnsZoneId'')), concat(parameters(''dnsZoneNames'').azurePowerBIAnalysisPrivateDnsZoneId, parameters(''dnsZoneNames'').azurePowerBIDedicatedPrivateDnsZoneId, parameters(''dnsZoneNames'').azurePowerBIPowerQueryPrivateDnsZoneId))), ''Disabled'', parameters(''effect''))]')
            groupId           = 'tenant'
            location          = '*'
            privateDnsZoneId  = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePowerBIAnalysisPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePowerBIAnalysisPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePowerBIAnalysisPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneId2 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePowerBIDedicatedPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePowerBIDedicatedPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePowerBIDedicatedPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneId3 = (Arm '[if(equals(parameters(''dnsZoneSubscriptionId''), ''''), parameters(''azurePowerBIPowerQueryPrivateDnsZoneId''), if(empty(parameters(''dnsZoneNames'').azurePowerBIPowerQueryPrivateDnsZoneId), '''', format(''/subscriptions/{0}/resourceGroups/{1}/providers/{2}/{3}'', parameters(''dnsZoneSubscriptionId''), toLower(parameters(''dnsZoneResourceGroupName'')), parameters(''dnsZoneResourceType''), replace(replace(parameters(''dnsZoneNames'').azurePowerBIPowerQueryPrivateDnsZoneId, ''{regionName}'', parameters(''dnsZoneRegion'')), ''{regionCode}'', parameters(''dnzZoneRegionShortNames'')[parameters(''dnsZoneRegion'')]))))]')
            privateDnsZoneId4 = (Arm '['''']')
            resourceType      = 'Microsoft.PowerBI/privateLinkServicesForPowerBI'
        }
    }
}
