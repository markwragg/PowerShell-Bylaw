# Converted from Deny-CognitiveServices-Resource-Kinds.alz_policy_definition.json by ConvertTo-Bylaw.
Policy 'Deny-CognitiveServices-Resource-Kinds' {

    Properties @{
        DisplayName = 'Only explicit kinds for Cognitive Services should be allowed'
        Description = 'Azure Cognitive Services should only create explicit allowed kinds.'
        Category    = 'Cognitive Services'
        Version     = '1.0.0'
        Mode        = 'All'
        Metadata    = [ordered]@{ alzCloudEnvironments = @('AzureCloud', 'AzureChinaCloud', 'AzureUSGovernment'); source = 'https://github.com/Azure/Enterprise-Scale/' }
    }

    Parameter AllowedKinds @{
        Type          = 'array'
        AllowedValues = @('AnomalyDetector', 'ComputerVision', 'CognitiveServices', 'ContentModerator', 'CustomVision.Training', 'CustomVision.Prediction', 'Face', 'FormRecognizer', 'ImmersiveReader', 'LUIS', 'Personalizer', 'SpeechServices', 'TextAnalytics', 'TextTranslation', 'OpenAI')
        Default       = @('AnomalyDetector', 'ComputerVision', 'CognitiveServices', 'ContentModerator', 'CustomVision.Training', 'CustomVision.Prediction', 'Face', 'FormRecognizer', 'ImmersiveReader', 'LUIS', 'Personalizer', 'SpeechServices', 'TextAnalytics', 'TextTranslation', 'OpenAI')
        DisplayName   = 'Effect'
        Description   = 'Select the allowed resource kinds to be used with Cognitive Services'
    }
    Parameter Effect @{
        AllowedValues = @('Audit', 'Deny', 'Disabled')
        Default       = 'Deny'
        DisplayName   = 'Effect'
        Description   = 'Enable or disable the execution of the policy'
    }

    Resource 'Microsoft.CognitiveServices/accounts' {

        Require 'kind is one of the AllowedKinds parameter' {
            Field kind | Must -BeIn (Param AllowedKinds)
        }
    }

    Effect (Param Effect)
}
