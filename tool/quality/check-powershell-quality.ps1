using namespace System.Management.Automation.Language

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-SourceFiles {
    $output = @(& git ls-files -coz --exclude-standard -- '*.ps1' '*.psm1' '*.psd1') -join "`n"
    if ($LASTEXITCODE -ne 0 -or !$output.EndsWith([char]0)) {
        throw 'Empty or incomplete PowerShell source inventory.'
    }
    $files = @($output.TrimEnd([char]0).Split([char]0) |
        Sort-Object -CaseSensitive -Unique | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    if ($files.Count -eq 0) { throw 'No PowerShell source files were checked.' }
    return $files
}

function Get-ScriptMetrics {
    param([ScriptBlockAst]$Block)

    $definition = $Block.Parent -as [FunctionDefinitionAst]
    $extent = $Block.Extent
    $parameters = 0
    if ($null -ne $definition) {
        $extent = $definition.Extent
        $parameters = @($definition.Parameters | Where-Object { $null -ne $_ }).Count
    }
    if ($null -ne $Block.ParamBlock) { $parameters += $Block.ParamBlock.Parameters.Count }
    $lines = $extent.EndLineNumber - $extent.StartLineNumber + 1
    if ($null -eq $Block.Parent) { $lines = Get-ScriptBodyLines $Block }
    return @{ lines = $lines; parameters = $parameters; cyclomatic = 1; cognitive = 0; nesting = 0 }
}

function Add-ExtentLines {
    param([IScriptExtent]$Extent, [System.Collections.Generic.HashSet[int]]$Lines)

    for ($line = $Extent.StartLineNumber; $line -le $Extent.EndLineNumber; $line++) {
        [void]$Lines.Add($line)
    }
}

function Get-ScriptBodyLines {
    param([ScriptBlockAst]$Block)

    $lines = [System.Collections.Generic.HashSet[int]]::new()
    if ($null -ne $Block.ParamBlock) { Add-ExtentLines $Block.ParamBlock.Extent $lines }
    foreach ($section in $Block.DynamicParamBlock, $Block.BeginBlock, $Block.ProcessBlock,
                         $Block.EndBlock, $Block.CleanBlock) {
        if ($null -eq $section) { continue }
        foreach ($statement in $section.Statements) {
            if ($statement -is [FunctionDefinitionAst] -or $statement -is [TypeDefinitionAst]) { continue }
            Add-ExtentLines $statement.Extent $lines
        }
    }
    return $lines.Count
}

function Get-NestingDepth {
    param([Ast]$Node, [ScriptBlockAst]$Block)

    $depth = 0
    for ($parent = $Node; $null -ne $parent -and $parent -ne $Block; $parent = $parent.Parent) {
        if ($parent -is [StatementBlockAst]) { $depth++ }
    }
    return $depth
}

function Add-FlowMetrics {
    param([Ast]$Node, [hashtable]$Metrics, [int]$Depth)

    $Metrics.nesting = [Math]::Max($Metrics.nesting, $Depth)
    if ($Node -is [IfStatementAst]) {
        $Metrics.cyclomatic += $Node.Clauses.Count
        $Metrics.cognitive += $Node.Clauses.Count + $Depth
        if ($null -ne $Node.ElseClause) { $Metrics.cognitive++ }
    } elseif ($Node -is [SwitchStatementAst]) {
        $Metrics.cyclomatic += $Node.Clauses.Count
        $Metrics.cognitive += 1 + $Depth
    } elseif ($Node -is [LoopStatementAst] -or $Node -is [CatchClauseAst] -or
              $Node -is [TrapStatementAst] -or $Node -is [TernaryExpressionAst]) {
        $Metrics.cyclomatic++
        $Metrics.cognitive += 1 + $Depth
    } elseif ($Node -is [PipelineChainAst] -or
              ($Node -is [BinaryExpressionAst] -and $Node.Operator -in 'And', 'Or', 'QuestionQuestion') -or
              ($Node -is [AssignmentStatementAst] -and $Node.Operator -eq 'QuestionQuestionEquals')) {
        $Metrics.cyclomatic++
        $Metrics.cognitive++
    }
}

function Get-BlockViolations {
    param([ScriptBlockAst]$Block, [string]$File, [hashtable]$Limits)

    $metrics = Get-ScriptMetrics $Block
    foreach ($node in $Block.FindAll({ param([Ast]$Node) $Node -isnot [ScriptBlockAst] }, $false)) {
        Add-FlowMetrics $node $metrics (Get-NestingDepth $node $Block)
    }
    $location = "${File}:$($Block.Extent.StartLineNumber):$($Block.Extent.StartColumnNumber)"
    foreach ($metric in $Limits.Keys) {
        if ($metrics[$metric] -gt $Limits[$metric]) {
            "$location has $metric $($metrics[$metric]) (limit $($Limits[$metric]))."
        }
    }
}

function Get-FileViolations {
    param([string]$File, [hashtable]$Limits)

    $source = (Resolve-Path -LiteralPath $File).ProviderPath
    $lines = [IO.File]::ReadAllLines($source).Length
    if ($lines -gt 500) { "$File has $lines lines (file limit 500)." }
    $tokens = $null
    $errors = $null
    $root = [Parser]::ParseFile($source, [ref]$tokens, [ref]$errors)
    foreach ($problem in $errors) {
        "${File}:$($problem.Extent.StartLineNumber):$($problem.Extent.StartColumnNumber) cannot parse PowerShell ($($problem.ErrorId))."
    }
    if ($errors.Count -ne 0) { return }
    $blocks = $root.FindAll({ param([Ast]$Node) $Node -is [ScriptBlockAst] }, $true)
    foreach ($block in $blocks) { Get-BlockViolations $block $File $Limits }
}

$limits = @{ lines = 100; parameters = 6; cyclomatic = 20; cognitive = 25; nesting = 4 }
$files = @(Get-SourceFiles)
$violations = @(foreach ($file in $files) { Get-FileViolations $file $limits })
if ($violations.Count -ne 0) {
    [Console]::Error.WriteLine($violations -join [Environment]::NewLine)
    [Console]::Error.WriteLine("PowerShell quality failed with $($violations.Count) findings in $($files.Count) checked files.")
    exit 1
}
Write-Output "PowerShell quality passed for $($files.Count) files."
