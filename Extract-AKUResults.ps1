param(
    [string]$Semester = "1",
    [string]$InputFolder,
    [string]$OutputCsv
)

if (-not $InputFolder) {
    $InputFolder = ".\results\sem$Semester"
}
if (-not $OutputCsv) {
    $OutputCsv = ".\results-sem$Semester.csv"
}

function Decode-Html {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ""
    }

    return [System.Net.WebUtility]::HtmlDecode($Text).Trim()
}

function Strip-Html {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ""
    }

    $text = $Text -replace '<[^>]+>', ''
    $text = Decode-Html $text
    $text = $text -replace '\s+', ' '
    return $text.Trim()
}

function Extract-SpanValue {
    param(
        [string]$Html,
        [string]$Id
    )

    $pattern = "<span[^>]*id=`"$Id`"[^>]*>(.*?)</span>"
    $match = [regex]::Match($Html, $pattern, "Singleline, IgnoreCase")

    if ($match.Success) {
        $value = Strip-Html $match.Groups[1].Value
        return ($value -replace '^\s*:\s*', '').Trim()
    }

    return ""
}

function Extract-Subjects {
    param([string]$Html)

    $subjects = @()

    # Matches rows like:
    # <tr align='center'><td>1</td><td>3LLB101</td><td>Law of Contracts-I</td>...
    $rowPattern = "<tr\s+align=['""]center['""][^>]*>(.*?)((?=<tr\s+align=['""]center['""])|</table>)"
    $rowMatches = [regex]::Matches($Html, $rowPattern, "Singleline, IgnoreCase")

    foreach ($rowMatch in $rowMatches) {
        $rowHtml = $rowMatch.Groups[1].Value

        $cellMatches = [regex]::Matches($rowHtml, "<td[^>]*>(.*?)</td>", "Singleline, IgnoreCase")

        if ($cellMatches.Count -ge 7) {
            $sno       = Strip-Html $cellMatches[0].Groups[1].Value
            $code      = Strip-Html $cellMatches[1].Groups[1].Value
            $subject   = Strip-Html $cellMatches[2].Groups[1].Value
            $maxMarks  = Strip-Html $cellMatches[3].Groups[1].Value
            $marks     = Strip-Html $cellMatches[4].Groups[1].Value
            $grade     = Strip-Html $cellMatches[5].Groups[1].Value
            $result    = Strip-Html $cellMatches[6].Groups[1].Value

            if ($code -and $subject) {
                $subjects += [PSCustomObject]@{
                    SNo      = $sno
                    Code     = $code
                    Subject  = $subject
                    MaxMarks = $maxMarks
                    Marks    = $marks
                    Grade    = $grade
                    Result   = $result
                }
            }
        }
    }

    return $subjects
}

$files = Get-ChildItem -Path $InputFolder -Filter "*.html" -File | Sort-Object Name

$parsedResults = @()
$maxSubjects = 0

foreach ($file in $files) {
    Write-Host "Parsing $($file.Name)..."

    $html = Get-Content -Path $file.FullName -Raw

    $regNo = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_lblregno"
    $name  = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_lblName"
    $sgpa  = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_SGPA"
    $remark = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_lblResultRemark"
    # CGPA2/CGPA3 are hidden on the portal until a student has 2+/3+ semesters of results;
    # they hold AKU's own official cumulative CGPA once populated, so capture them if present
    # rather than computing CGPA ourselves.
    $cgpa2 = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_CGPA2"
    $cgpa3 = Extract-SpanValue -Html $html -Id "ContentPlaceHolder1_CGPA3"

    $sgpa = ($sgpa -replace '^SGPA\s*:\s*', '').Trim()
    $remark = ($remark -replace '^REMARKS\s*:\s*', '').Trim()
    $cgpa2 = ($cgpa2 -replace '^.*?:\s*', '').Trim()
    $cgpa3 = ($cgpa3 -replace '^.*?:\s*', '').Trim()

    if (-not $regNo) {
        # fallback from filename if page has no result
        $regNo = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
    }

    $subjects = Extract-Subjects -Html $html

    if ($subjects.Count -gt $maxSubjects) {
        $maxSubjects = $subjects.Count
    }

    $parsedResults += [PSCustomObject]@{
        RegNo    = $regNo
        Name     = $name
        Subjects = $subjects
        Remarks  = $remark
        SGPA     = $sgpa
        CGPA2    = $cgpa2
        CGPA3    = $cgpa3
        SourceFile = $file.Name
    }
}

$csvRows = @()

foreach ($result in $parsedResults) {
    $row = [ordered]@{
        "Reg No" = $result.RegNo
        "Name"   = $result.Name
    }

    for ($i = 0; $i -lt $maxSubjects; $i++) {
        $columnName = "Paper Code $($i + 1) / Subject $($i + 1)"

        if ($i -lt $result.Subjects.Count) {
            $subject = $result.Subjects[$i]

            $row[$columnName] = "$($subject.Code) / $($subject.Subject) | Marks: $($subject.Marks)/$($subject.MaxMarks) | Grade: $($subject.Grade) | Result: $($subject.Result)"
        }
        else {
            $row[$columnName] = ""
        }
    }

    $row["Remarks"] = $result.Remarks
    $row["SGPA"] = $result.SGPA
    $row["CGPA2"] = $result.CGPA2
    $row["CGPA3"] = $result.CGPA3
    $row["Source File"] = $result.SourceFile

    $csvRows += [PSCustomObject]$row
}

$csvRows | Export-Csv -Path $OutputCsv -NoTypeInformation -Encoding UTF8

Write-Host ""
Write-Host "Done. CSV created at: $OutputCsv"
Write-Host "Files processed: $($files.Count)"
Write-Host "Rows exported: $($csvRows.Count)"