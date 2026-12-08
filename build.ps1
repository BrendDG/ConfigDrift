<#
.SYNOPSIS
    Het enige startpunt om ConfigDrift te controleren en te testen, lokaal en in de CI-pijplijn.

.DESCRIPTION
    De CI-workflow roept dit script aan en bevat zelf geen logica. Zo doet de pijplijn
    exact hetzelfde als wat je lokaal draait, en kan je elke rode build lokaal naspelen.

    Taken:
    - Manifest         Test-ModuleManifest op het manifest, en een importtest van de module.
    - Test             Pester 5 over Tests/, zonder de tag Integration. Schrijft testresultaten
                       en code coverage weg in TestResults/.
    - CI               Manifest en daarna Test. Dit is wat de pijplijn aanroept.
    - IntegrationTest  Enkel de tests met de tag Integration, tegen het lab. Nooit in CI.

    Het script eindigt met exitcode 0 als alles slaagt en met 1 als er iets faalt. Zonder
    die exitcode zou de pijplijn groen blijven terwijl er iets stuk is.

.PARAMETER Task
    De taak die uitgevoerd wordt: Manifest, Test, CI of IntegrationTest.

.EXAMPLE
    ./build.ps1 -Task CI

    Controleert het manifest en draait alle unit-tests, zoals de pijplijn dat doet.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Test', 'Manifest', 'CI', 'IntegrationTest')]
    [string]$Task
)

$ErrorActionPreference = 'Stop'

$manifestPath = Join-Path -Path $PSScriptRoot -ChildPath 'ConfigDrift\ConfigDrift.psd1'
$moduleFolder = Join-Path -Path $PSScriptRoot -ChildPath 'ConfigDrift'
$testFolder = Join-Path -Path $PSScriptRoot -ChildPath 'Tests'
$resultFolder = Join-Path -Path $PSScriptRoot -ChildPath 'TestResults'

function Invoke-ManifestTask {
    # Geeft $true terug als het manifest klopt en de module laadt, anders $false.
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    Write-Information -MessageData '== Manifest controleren ==' -InformationAction Continue
    try {
        $manifest = Test-ModuleManifest -Path $manifestPath -ErrorAction Stop
        $message = 'Manifest in orde: {0} {1}' -f $manifest.Name, $manifest.Version
        Write-Information -MessageData $message -InformationAction Continue

        Import-Module -Name $manifestPath -Force -ErrorAction Stop
        Write-Information -MessageData 'Module importeert zonder fouten.' -InformationAction Continue
        return $true
    }
    catch {
        Write-Error -Message ('Manifest of import mislukt: {0}' -f $_.Exception.Message) -ErrorAction Continue
        return $false
    }
}

function Invoke-PesterTask {
    # Draait Pester 5. Met -Integration enkel de tests met de tag Integration, anders alle
    # andere tests met coverage. Geeft $true terug als er niets gefaald is.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$Integration
    )

    # Het project schrijft Pester 5 voor. Staat er ook een nieuwere versie op de machine,
    # dan wordt die eerst uit de sessie gehaald, zodat altijd Pester 5 gebruikt wordt.
    Get-Module -Name 'Pester' | Where-Object -Property Version -GE '6.0.0' | Remove-Module -Force
    Import-Module -Name 'Pester' -MinimumVersion '5.0.0' -MaximumVersion '5.99.99' -ErrorAction Stop
    $pesterVersion = (Get-Module -Name 'Pester').Version
    Write-Information -MessageData ('== Pester {0} ==' -f $pesterVersion) -InformationAction Continue

    $null = New-Item -Path $resultFolder -ItemType Directory -Force

    $configuration = New-PesterConfiguration
    $configuration.Run.Path = $testFolder
    $configuration.Run.PassThru = $true
    $configuration.Output.Verbosity = 'Detailed'
    $configuration.TestResult.Enabled = $true
    $configuration.TestResult.OutputFormat = 'NUnitXml'

    if ($Integration) {
        $configuration.Filter.Tag = 'Integration'
        $configuration.TestResult.OutputPath = Join-Path -Path $resultFolder -ChildPath 'integrationResults.xml'
    }
    else {
        $configuration.Filter.ExcludeTag = 'Integration'
        $configuration.TestResult.OutputPath = Join-Path -Path $resultFolder -ChildPath 'testResults.xml'
        $configuration.CodeCoverage.Enabled = $true
        $configuration.CodeCoverage.Path = $moduleFolder
        $configuration.CodeCoverage.OutputFormat = 'JaCoCo'
        $configuration.CodeCoverage.OutputPath = Join-Path -Path $resultFolder -ChildPath 'coverage.xml'
    }

    $result = Invoke-Pester -Configuration $configuration

    # Tests die door de tagfilter uitgesloten zijn, tellen als NotRun en niet als uitgevoerd.
    $executedCount = $result.TotalCount - $result.NotRunCount
    if ($executedCount -eq 0) {
        if ($Integration) {
            # Nog geen integratietests geschreven is geen fout: er is dan niets om te controleren.
            Write-Warning -Message 'Er zijn geen tests met de tag Integration gevonden.'
            return $true
        }
        # Geen enkele unit-test vinden wijst wel op een fout, bijvoorbeeld een verkeerd pad.
        Write-Error -Message 'Er zijn geen unit-tests gevonden in Tests/.' -ErrorAction Continue
        return $false
    }

    if ($result.FailedCount -gt 0 -or $result.Result -ne 'Passed') {
        $message = 'Pester: {0} test(s) gefaald, resultaat {1}.' -f $result.FailedCount, $result.Result
        Write-Error -Message $message -ErrorAction Continue
        return $false
    }

    $message = 'Pester: alle {0} tests geslaagd.' -f $result.PassedCount
    Write-Information -MessageData $message -InformationAction Continue
    return $true
}

$succeeded = switch ($Task) {
    'Manifest' { Invoke-ManifestTask }
    'Test' { Invoke-PesterTask }
    'CI' { (Invoke-ManifestTask) -and (Invoke-PesterTask) }
    'IntegrationTest' { Invoke-PesterTask -Integration }
}

if ($succeeded) {
    Write-Information -MessageData ('== Taak {0} geslaagd ==' -f $Task) -InformationAction Continue
    exit 0
}

Write-Error -Message ('Taak {0} mislukt.' -f $Task) -ErrorAction Continue
exit 1
