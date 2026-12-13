param([int] $Port = 5555, [Parameter(Mandatory)][string] $Log)
# Minimal NuGet V3 push endpoint: advertises package and symbol publication and records each upload.
$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
$index = @"
{"version":"3.0.0","resources":[
 {"@id":"http://localhost:$Port/api/v2/package","@type":"PackagePublish/2.0.0"},
 {"@id":"http://localhost:$Port/api/v2/symbolpackage","@type":"SymbolPackagePublish/4.9.0"}]}
"@
while ($listener.IsListening) {
    $context = $listener.GetContext()
    $request = $context.Request
    $body = [IO.StreamReader]::new($request.InputStream, [Text.Encoding]::Latin1).ReadToEnd()
    $name = [regex]::Match($body, 'filename="?([^";\r\n]+)').Groups[1].Value
    "$($request.HttpMethod) $($request.Url.AbsolutePath) key=$($request.Headers['X-NuGet-ApiKey']) file=$name" | Add-Content -LiteralPath $Log
    $response = $context.Response
    if ($request.Url.AbsolutePath -eq '/v3/index.json') {
        $payload = [Text.Encoding]::UTF8.GetBytes($index)
        $response.ContentType = 'application/json'
        $response.OutputStream.Write($payload, 0, $payload.Length)
    }
    else { $response.StatusCode = 201 }
    $response.Close()
}
