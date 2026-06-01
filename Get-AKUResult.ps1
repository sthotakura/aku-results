param(
    [Parameter(Mandatory = $true)]
    [string]$RegisterNumber,

    [Parameter(Mandatory = $true)]
    [string]$Semester,

    [string]$OutputFile = ".\result.html"
)

$uri = "https://pg.akuexams.com/Student_Results.aspx"

$session = New-Object Microsoft.PowerShell.Commands.WebRequestSession
$session.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/148.0.0.0 Safari/537.36"

$headers = @{
    "accept"           = "*/*"
    "accept-language"  = "en-GB,en;q=0.8"
    "cache-control"    = "no-cache"
    "origin"           = "https://pg.akuexams.com"
    "pragma"           = "no-cache"
    "referer"          = $uri
    "x-microsoftajax"  = "Delta=true"
    "x-requested-with" = "XMLHttpRequest"
}

$body = @{
    "ctl00`$ScriptManager1" = "ctl00`$ContentPlaceHolder1`$upl|ctl00`$ContentPlaceHolder1`$btnGetResult"
    "ctl00`$ContentPlaceHolder1`$txtregno" = $RegisterNumber
    "ctl00`$ContentPlaceHolder1`$ddlSem" = $Semester

    "__EVENTTARGET" = ""
    "__EVENTARGUMENT" = ""
    "__LASTFOCUS" = ""

    "__VIEWSTATE" = "/wEPDwUJNDcxMTg3ODMwD2QWAmYPZBYCAgMPZBYCAgMPZBYCAgEPZBYCZg9kFiACAQ8PFgIeBFRleHQFCjI1NTAxMjIwNTdkZAIDDxAPFgYeDURhdGFUZXh0RmllbGQFA1NFTR4ORGF0YVZhbHVlRmllbGQFA1NFTR4LXyFEYXRhQm91bmRnZBAVAgpTZWxlY3QgU2VtATEVAgpTZWxlY3QgU2VtATEUKwMCZ2cWAQIBZAIHDw8WAh4HRW5hYmxlZGdkZAIJDw8WAh8ABUZMLkwuQiAzIFlFQVJTIEkgU0VNRVNURVIgUkVHVUxBUiBFWEFNSU5BVElPTlMgUkVTVUxUUyBIRUxEIElOIEZFQi0yMDI2ZGQCCw8WAh4JaW5uZXJodG1sBQhTRVAtMjAyNGQCDQ8PFgIfAAUYIDogRE9ORU1QVURJIFNVTklMIENIQU5EZGQCDw8PFgIfAAUQIDogTC5MLkIgMyB5ZWFyc2RkAhEPDxYCHwAFDSA6IDI1NTAxMjIwNTdkZAIZDw8WAh8ABUIgOiBJTkRJUkEgUFJJWUFEQVJTSU5JIExBVyBDT0xMRUdFLEtFU0FWQU5BR0FSLCBQRUxMVVIgUk9BRCxPTkdPTEVkZAIbDw8WAh8ABQ0gOiBJIFNFTUVTVEVSZGQCHw8PFgQfAAULU0dQQSA6IDYuNjQeB1Zpc2libGVnZGQCIw8PFgQfAGUfBmhkZAIlDw8WAh8AZWRkAicPDxYCHwBlZGQCKQ8PFgYfAAUOUkVNQVJLUyA6IFBBU1MeCUZvcmVDb2xvcgpPHgRfIVNCAgRkZAItDxYCHwZnFgICAQ8WAh8FBUtBcHBseSBSZXZhbHVhdGlvbiBUaHJvdWdoIE9ubGluZSBpbiBjb2xsZWdlIE9ubHksIExhc3QgRGF0ZSBpcyAoMDgvMDYvMjAyNilkZK+BriCfgc1lhnVD6ibad1Y6zyd9qprsmW7fWCuox6vW"

    "__VIEWSTATEGENERATOR" = "6DB0BEDD"

    "__EVENTVALIDATION" = "/wEdAAfidjXvRZ7WvzRWcoWvl8wPCkQdxp4KjJiEA2eIFlb2VvfHDXbNJpLiZ1idBE/PG/K4v9WUWPLuyTZjrkUpvgFQzkScqoFwf8Lff/83HiWJq9LGo8O8y2am4TGIs9v3QCHSEwfOn6alsRzJy8wv1jf1SI7VkECSPjolfjhOez1szDPcVCFuftNQ9d6dRccn7n0="

    "__ASYNCPOST" = "true"
    "ctl00`$ContentPlaceHolder1`$btnGetResult" = "GET RESULT"
}

try {
    $response = Invoke-WebRequest `
        -UseBasicParsing `
        -Uri $uri `
        -Method POST `
        -WebSession $session `
        -Headers $headers `
        -ContentType "application/x-www-form-urlencoded; charset=UTF-8" `
        -Body $body

    $response.Content | Out-File -FilePath $OutputFile -Encoding UTF8

    Write-Host "Result saved to: $OutputFile"
}
catch {
    Write-Error "Request failed: $($_.Exception.Message)"
}