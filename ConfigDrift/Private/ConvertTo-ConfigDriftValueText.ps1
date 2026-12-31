function ConvertTo-ConfigDriftValueText {
    <#
    .SYNOPSIS
        Zet een waarde om naar één regel leesbare en eenduidige tekst.

    .DESCRIPTION
        De tekst is JSON. Dat is leesbaar voor een mens, en ConvertFrom-Json maakt er zonder
        verlies weer een object van. Een samengestelde waarde, zoals een firewallregel met poort
        en protocol, komt er dus volledig in. $null wordt null: de instelling bestond niet.

        Geheimen worden vervangen door ***verborgen***:
        - een wachtwoord- of credentialobject
        - een veld waarvan de naam op een geheim wijst, zoals Password
        - het veld Value van een instelling waarvan de naam op een geheim wijst, zoals de
          registerwaarde DefaultPassword. Een getal wordt niet verborgen: dat is een schakelaar,
          zoals DisablePasswordChange = 0, en geen wachtwoord.
        - elke tekst waarin een wachtwoord zit, zoals Server=db;Password=...

    .PARAMETER Value
        De waarde: een tekst, een getal, een lijst of een object met velden.

    .EXAMPLE
        ConvertTo-ConfigDriftValueText -Value ([pscustomobject]@{ Name = 'HTTP-In'; LocalPort = 80 })

        Geeft {"Name":"HTTP-In","LocalPort":80}.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [object]$Value
    )

    $mask = '***verborgen***'
    $secretWord = 'password|passwd|pwd|passphrase|wachtwoord|secret|geheim|token|credential|' +
        'api[-_ ]?key|private[-_ ]?key'
    $secretInText = "($secretWord)\s*[=:]\s*\S"

    if ($Value -is [securestring] -or $Value -is [pscredential]) {
        return ConvertTo-Json -InputObject $mask -Compress
    }

    # Een hashtable heeft ook velden: hetzelfde behandelen, anders ontsnapt een geheim.
    if ($Value -is [System.Collections.IDictionary]) {
        $Value = [pscustomobject]$Value
    }

    # Een enkele tekst, een getal, een lijst of niets.
    if ($Value -isnot [System.Management.Automation.PSCustomObject]) {
        if ("$Value" -match $secretInText) {
            $Value = $mask
        }
        return ConvertTo-Json -InputObject $Value -Depth 5 -Compress
    }

    # Een object met velden. De naam van de instelling, of de laatste map van haar pad, verraadt
    # of het veld Value een geheim bevat.
    $lastFolder = ("$($Value.Path)".TrimEnd('\') -split '\\')[-1]
    $isSecretSetting = "$($Value.Name)" -match $secretWord -or $lastFolder -match $secretWord

    $fields = [ordered]@{}
    foreach ($property in $Value.PSObject.Properties) {
        $content = $property.Value
        $isNumber = $content -is [int] -or $content -is [long] -or $content -is [bool]

        $isSecret = $property.Name -match $secretWord -or
            ($isSecretSetting -and $property.Name -eq 'Value' -and -not $isNumber) -or
            "$content" -match $secretInText

        $fields[$property.Name] = ($isSecret -and $null -ne $content) ? $mask : $content
    }
    ConvertTo-Json -InputObject $fields -Depth 5 -Compress
}
