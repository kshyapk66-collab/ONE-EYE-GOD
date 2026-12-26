using System.Diagnostics;
using System.Text;
using System.Text.RegularExpressions;
using OneEyeGod.Core.Store;

namespace OneEyeGod.Service;

/// <summary>
/// Abilities learned from the Ultron resource pack the owner sent, rebuilt in ONE EYE GOD's own
/// code: making its own tools, a memory graph, workspace modes, overdrive, network audit,
/// clipboard, macros, meeting notes, flights, Android bridge, sentry lock, room lights,
/// git, processes, timers, desktop tidy, brightness and displays. Nothing of that repo is
/// embedded; only the ideas, in this app's style, behind the same guardian.
/// </summary>
public static class Powers
{
    public static string Home => Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    public static string ToolsFolder => Path.Combine(Home, "Documents", "ONE-EYE-GOD-tools");
    public static string NotesFolder => Path.Combine(Home, "Documents", "ONE-EYE-GOD-notes");

    /// <summary>Run one PowerShell script through stdin (never encoded: that pattern looks like a virus).</summary>
    public static async Task<(int Code, string Text)> Ps(string script, int seconds, CancellationToken c, bool sta = false)
    {
        using var proc = new Process
        {
            StartInfo = new ProcessStartInfo("powershell.exe", "-NoProfile -NonInteractive" + (sta ? " -STA" : "") + " -Command -")
            { WorkingDirectory = Home, RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false, CreateNoWindow = true },
        };
        proc.Start();
        await proc.StandardInput.WriteAsync(script);
        proc.StandardInput.Close();
        var outT = proc.StandardOutput.ReadToEndAsync(c);
        var errT = proc.StandardError.ReadToEndAsync(c);
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(c);
        limit.CancelAfter(TimeSpan.FromSeconds(Math.Clamp(seconds, 5, 600)));
        try { await proc.WaitForExitAsync(limit.Token); }
        catch (OperationCanceledException)
        {
            try { proc.Kill(true); } catch (InvalidOperationException) { }
            return (-1, "Stopped after " + seconds + " seconds.\n" + Cap(await outT + await errT));
        }
        var err = await errT;
        return (proc.ExitCode, Cap((await outT) + (err.Trim().Length > 0 ? "\n[errors]\n" + err : "")));
    }

    static string Cap(string t) => t.Length <= 9000 ? t.Trim() : t[..9000] + "\n[cut short]";

    /// <summary>What a self-made tool may never contain, whoever wrote it.</summary>
    public static string? Unsafe(string script)
    {
        if (Regex.IsMatch(script, @"(?i)\bformat\s+[a-z]:|shutdown|stop-computer|restart-computer|remove-item[^;|]*-recurse[^;|]*\b[a-z]:\\(\s|;|$)"))
            return "it could wipe or switch off the PC";
        if (Regex.IsMatch(script, @"(?i)\.env\b|id_rsa|id_ed25519|\.pem\b|\.key\b|credential|password|api[_-]?key|secret"))
            return "it touches secret files";
        if (Regex.IsMatch(script, @"(?i)invoke-expression|iex\s|downloadstring|frombase64string|-encodedcommand|start-process[^;|]*-windowstyle\s+hidden"))
            return "it hides what it runs";
        return null;
    }

    public static string SafeName(string raw)
    {
        var name = Regex.Replace(raw.Trim().ToLowerInvariant(), @"[^a-z0-9]+", "-").Trim('-');
        return name.Length == 0 ? "tool" : name[..Math.Min(name.Length, 48)];
    }

    /// <summary>Smart memory: meaning-close search over every fact, plus the graph around a topic.</summary>
    public static string MemoryGraph(Kernel k, string query)
    {
        var words = Words(query);
        var scored = new List<(double Score, Entity Entity, Fact Fact)>();
        foreach (var entity in k.Memory.Entities().Take(400))
            foreach (var fact in k.Memory.About(entity.Id))
            {
                var bag = Words(entity.Name + " " + fact.Key + " " + fact.Value);
                var hits = words.Count(w => bag.Any(b => b == w || b.StartsWith(w) || w.StartsWith(b)));
                if (hits > 0) scored.Add(((double)hits / Math.Max(1, words.Count), entity, fact));
            }
        var top = scored.OrderByDescending(x => x.Score).Take(10).ToList();
        if (top.Count == 0) return "Nothing in memory is close to that, even by meaning. Ask the owner, or save it with memory_save when they tell you.";
        var sb = new StringBuilder("Closest memories, best first (meaning-close, not only exact words):\n");
        foreach (var x in top) sb.AppendLine($"- {x.Entity.Name} | {x.Fact.Key}: {x.Fact.Value}");
        var around = k.Memory.Around(top[0].Entity.Id, 2).Take(8).ToList();
        if (around.Count > 0)
        {
            sb.AppendLine($"Connected to {top[0].Entity.Name}:");
            foreach (var a in around) sb.AppendLine($"- {a.Rel} -> {a.Entity.Name}");
        }
        return sb.ToString().Trim();
    }

    static List<string> Words(string s) =>
        Regex.Split(s.ToLowerInvariant(), @"[^a-z0-9]+").Where(w => w.Length > 2).Distinct().ToList();

    /// <summary>Workspace modes: which apps and volume each mood sets up.</summary>
    public static (string[] Apps, int Volume, string Says) Mode(string mode) => mode switch
    {
        "coding" => (["Visual Studio Code", "Windows Terminal"], 35, "Coding setup: editor and terminal open, volume low for focus."),
        "gaming" => (["Steam", "Discord"], 70, "Gaming setup: Steam and Discord open, volume up. Say overdrive for full power."),
        "research" => (["Notepad"], 25, "Research setup: notes open, volume low. Tell me the topic and I will search it."),
        "creative" => (["CapCut"], 50, "Creative setup: editor open. Give me the clip and the edit plan starts."),
        "chill" => (["YouTube"], 55, "Chill setup: YouTube open, volume easy."),
        _ => ([], 50, ""),
    };

    /// <summary>Room light modes, Ultron style: crimson alert, cyan coding, amber chill,
    /// blackout, daylight. Returns the colour and brightness, or null for an unknown mode.</summary>
    public static (string Rgb, int Percent)? LightMode(string mode) => mode.ToLowerInvariant() switch
    {
        "alert" or "crimson" or "red" => ("[255,30,30]", 100),
        "coding" or "cyan" or "blue" => ("[0,200,255]", 80),
        "chill" or "amber" => ("[255,170,40]", 45),
        "daylight" => ("[255,244,220]", 90),
        "blackout" or "stealth" or "off" => ("[0,0,0]", 0),
        _ => null,
    };

    /// <summary>Which light mode each workspace mood wears.</summary>
    public static string LightForMode(string mode) => mode.ToLowerInvariant() switch
    {
        "coding" => "coding", "gaming" => "alert", "research" => "daylight",
        "creative" => "chill", "chill" => "chill", _ => "daylight",
    };

    public static bool LightConnected(Kernel k) =>
        !string.IsNullOrWhiteSpace(k.Settings.Get("homeassistant.url")) &&
        !string.IsNullOrWhiteSpace(k.Settings.Get("homeassistant.token"));

    /// <summary>Set room lights through Home Assistant. Caller checks LightConnected first.</summary>
    public static async Task<(bool Ok, string Text)> RoomLight(Kernel k, string rgb, int percent, string? entity, CancellationToken c)
    {
        var url = k.Settings.Get("homeassistant.url")!.TrimEnd('/');
        var token = k.Settings.Get("homeassistant.token")!;
        var service = percent <= 0 ? "turn_off" : "turn_on";
        var extra = percent <= 0 ? "" : ",\"rgb_color\":" + rgb + ",\"brightness_pct\":" + Math.Clamp(percent, 1, 100);
        var body = "{\"entity_id\":" + (entity is { Length: > 0 } id ? "\"" + id.Replace("\"", "") + "\"" : "\"all\"") + extra + "}";
        var script = "$h = @{ Authorization = 'Bearer " + token.Replace("'", "''") + "'; 'Content-Type' = 'application/json' }; Invoke-RestMethod -Method Post -Uri " + Q(url + "/api/services/light/" + service) + " -Headers $h -Body " + Q(body) + " | Out-Null; Write-Output 'done'";
        var (code, text) = await Ps(script, 30, c);
        return (code == 0, code == 0 ? "Room light set." : "NOT DONE. Home Assistant did not answer. " + text);
    }

    public static string Q(string s) => "'" + s.Replace("'", "''") + "'";
}
