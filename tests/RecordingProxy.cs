// An HTTPS proxy for the rejection tests: it records the target of every CONNECT request, tunnels it, and refuses the
// blocked hosts, so a test can prove that a rejected case never reached a push endpoint without contacting it.
// Usage: dotnet run --file tests/RecordingProxy.cs -- <port> <log-file> [blocked-host ...]
using System;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;

public static class RecordingProxy
{
    private static readonly object LogGate = new();

    public static async Task Main(string[] args)
    {
        var port = int.Parse(args[0]);
        var log = Path.GetFullPath(args[1]);
        var blocked = args.Skip(2).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var listener = new TcpListener(IPAddress.Loopback, port);
        listener.Start();
        Console.WriteLine($"Recording proxy listening on 127.0.0.1:{port}; refusing {string.Join(", ", blocked)}.");
        while (true)
        {
            var client = await listener.AcceptTcpClientAsync();
            _ = Task.Run(() => HandleAsync(client, log, blocked));
        }
    }

    private static async Task HandleAsync(TcpClient client, string log, System.Collections.Generic.HashSet<string> blocked)
    {
        try
        {
            using (client)
            {
                var stream = client.GetStream();
                var request = await ReadRequestLineAsync(stream);
                var parts = request.Split(' ');
                if (parts.Length < 2 || parts[0] != "CONNECT")
                {
                    await WriteAsync(stream, "HTTP/1.1 405 Method Not Allowed\r\nContent-Length: 0\r\n\r\n");
                    return;
                }
                var target = parts[1];
                var separator = target.LastIndexOf(':');
                var host = separator > 0 ? target[..separator] : target;
                var refused = blocked.Contains(host);
                lock (LogGate)
                {
                    File.AppendAllText(log, $"CONNECT {target} {(refused ? "refused" : "tunneled")}{Environment.NewLine}");
                }
                if (refused)
                {
                    await WriteAsync(stream, "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n");
                    return;
                }
                using var upstream = new TcpClient();
                await upstream.ConnectAsync(host, separator > 0 ? int.Parse(target[(separator + 1)..]) : 443);
                await WriteAsync(stream, "HTTP/1.1 200 Connection Established\r\n\r\n");
                var remote = upstream.GetStream();
                await Task.WhenAny(stream.CopyToAsync(remote), remote.CopyToAsync(stream));
            }
        }
        catch (Exception exception) when (exception is IOException or SocketException or ObjectDisposedException)
        {
            // A client or upstream that closes early ends only its own tunnel.
        }
    }

    // Reads the request headers and returns the request line; a CONNECT request has no body.
    private static async Task<string> ReadRequestLineAsync(NetworkStream stream)
    {
        var headers = new StringBuilder();
        var buffer = new byte[1];
        while (!headers.ToString().EndsWith("\r\n\r\n", StringComparison.Ordinal) && headers.Length < 16384)
        {
            if (await stream.ReadAsync(buffer) == 0)
            {
                break;
            }
            headers.Append((char)buffer[0]);
        }
        return headers.ToString().Split("\r\n")[0];
    }

    private static Task WriteAsync(NetworkStream stream, string text)
    {
        var bytes = Encoding.ASCII.GetBytes(text);
        return stream.WriteAsync(bytes, 0, bytes.Length);
    }
}
