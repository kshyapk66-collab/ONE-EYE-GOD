using System.Diagnostics;

namespace OneEyeGod.Service;

/// <summary>Face sentry: presence watch through the webcam, only on the owner's order.
/// The engine is gesture/sentry.py beside the program: OpenCV counts faces locally, a preview
/// window stays on screen the whole time, no photo is saved and nothing leaves the PC. One face
/// means the owner is at the PC; no face, or a second face, starts a warning countdown on the
/// preview and then locks the PC. It never identifies who a face is.</summary>
public sealed class Sentry
{
    Process? _proc;
    public bool On => _proc is { HasExited: false };

    static string? Script()
    {
        for (var d = new DirectoryInfo(AppContext.BaseDirectory); d != null; d = d.Parent)
        {
            var p = Path.Combine(d.FullName, "gesture", "sentry.py");
            if (File.Exists(p)) return p;
        }
        return null;
    }

    static string? Python()
    {
        foreach (var name in new[] { "python", "py", "python3" })
        {
            try
            {
                using var p = Process.Start(new ProcessStartInfo(name, "--version") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true });
                if (p != null && p.WaitForExit(4000) && p.ExitCode == 0) return name;
            }
            catch (System.ComponentModel.Win32Exception) { }
        }
        return null;
    }

    static async Task<string> Run(string exe, string args, int seconds, CancellationToken c)
    {
        using var p = Process.Start(new ProcessStartInfo(exe, args) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true })!;
        var outT = p.StandardOutput.ReadToEndAsync(c); var errT = p.StandardError.ReadToEndAsync(c);
        using var limit = CancellationTokenSource.CreateLinkedTokenSource(c); limit.CancelAfter(TimeSpan.FromSeconds(seconds));
        try { await p.WaitForExitAsync(limit.Token); }
        catch (OperationCanceledException) { try { p.Kill(true); } catch (InvalidOperationException) { } return "TIMEOUT"; }
        return (await outT) + await errT;
    }

    async Task<string?> Ready(CancellationToken c)
    {
        if (Script() == null) return "The sentry engine is not next to this copy of ONE EYE GOD.";
        if (Python() is not { } py) return "Face sentry needs Python on this PC and it is not installed. Tell the owner: Python chahiye, python.org se install karna hoga, phir main sentry chala sakta hoon.";
        var check = await Run(py, "-c \"import cv2; print('OK')\"", 30, c);
        if (!check.Contains("OK"))
        {
            var pip = await Run(py, "-m pip install --user --quiet opencv-python", 600, c);
            check = await Run(py, "-c \"import cv2; print('OK')\"", 30, c);
            if (!check.Contains("OK")) return "I could not set up face sentry on this PC. " + (pip.Length > 300 ? pip[^300..] : pip);
        }
        return null;
    }

    static string CameraWhy() { Admin.OpenWindowsSettings("privacy-webcam"); return "NOT DONE. The webcam did not open. One of three reasons: no camera on this PC, another app is using it, or Windows camera privacy is off. I opened Settings, Privacy, Camera: turn on camera access and allow desktop apps, close any app using the camera, then ask me again."; }

    /// <summary>Enroll step: prove the camera sees exactly one face before watch is trusted.</summary>
    public async Task<string> Enroll(CancellationToken c)
    {
        if (await Ready(c) is { } why) return "NOT DONE. " + why;
        var r = await Run(Python()!, $"\"{Script()}\" check", 30, c);
        if (r.Contains("NO_CAMERA")) return CameraWhy();
        return r.Contains("FACE_OK")
            ? "Face sentry is ready: the camera sees one face clearly. No photo was saved and nothing left this PC. Say 'sentry on karo' and I will watch: if you leave, or a second face appears, the preview warns first and then the PC locks."
            : "NOT DONE. The camera could not see one clear face. Sit in front of the webcam with light on your face, then say 'sentry seekho' again. Nothing was saved.";
    }

    public async Task<string> Start(CancellationToken c)
    {
        if (On) return "Face sentry is already on. The preview window shows the camera watch; leave the PC or a second face appears and it warns, then locks. Say 'sentry band karo' to stop.";
        if (await Ready(c) is { } why) return "NOT DONE. " + why;
        _proc = Process.Start(new ProcessStartInfo(Python()!, $"\"{Script()}\" watch 20 15") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true });
        await Task.Delay(2500, c);
        if (_proc == null || _proc.HasExited)
        {
            var err = _proc == null ? "" : await _proc.StandardError.ReadToEndAsync(c);
            _proc = null;
            return err.Contains("NO_CAMERA") ? CameraWhy() : "NOT DONE. Face sentry could not start. " + (err.Length > 300 ? err[^300..] : err);
        }
        return "Face sentry on. Camera preview is on screen the whole time, so it is never a secret, and no photo is saved. One face: all good. You leave, or a second face appears: the preview warns for 15 seconds, then the PC locks. Come back in time and the warning cancels. Say 'sentry band karo' to stop.";
    }

    public string Stop()
    {
        if (!On) { _proc = null; return "Face sentry is already off. The webcam is not being used."; }
        try { _proc!.Kill(true); } catch (InvalidOperationException) { }
        _proc = null;
        return "Face sentry off. Webcam band, camera is not being used any more.";
    }
}
