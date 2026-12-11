function Test-ConfigDriftValueEqual {
    <#
    .SYNOPSIS
        Gaat na of een gewenste en een werkelijke waarde gelijk zijn.

    .DESCRIPTION
        Vergelijkt als tekst, zodat het getal 80 en de tekst '80' gelijk zijn. Een waarde mag ook
        een lijst zijn: dan moet elk element gelijk zijn, in dezelfde volgorde.

    .PARAMETER DesiredValue
        De waarde uit de configuratie.

    .PARAMETER ActualValue
        De waarde op de server.

    .PARAMETER CaseSensitive
        Maakt onderscheid tussen hoofdletters en kleine letters.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()]
        [object]$DesiredValue,

        [AllowNull()]
        [object]$ActualValue,

        [switch]$CaseSensitive
    )

    $desiredItems = @($DesiredValue)
    $actualItems = @($ActualValue)

    if ($desiredItems.Count -ne $actualItems.Count) {
        return $false
    }

    for ($index = 0; $index -lt $desiredItems.Count; $index++) {
        $desiredText = [string]$desiredItems[$index]
        $actualText = [string]$actualItems[$index]

        $isEqual = $CaseSensitive ? ($desiredText -ceq $actualText) : ($desiredText -eq $actualText)
        if (-not $isEqual) {
            return $false
        }
    }

    $true
}
