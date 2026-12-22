using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace Photo3dKasten;

/// <summary>
/// Fenster mit der Oberfläche aus Web/. Zuständig für alles, was die Oberfläche nicht selbst darf:
/// Speicherdialoge, Dateien ablegen, Explorer und PrusaSlicer. Gegenstück: Web/src/host.js.
/// </summary>
internal sealed class MainForm : Form
{
    // „.invalid“ kann nie eine echte Internetadresse sein, die App lädt nichts aus dem Netz.
    private const string Origin = "https://photo3dkasten.invalid/";

    private readonly WebView2 _web = new() { Dock = DockStyle.Fill };
    private readonly string? _selfTestFolder;

    /// <summary>Gewählter Speicherort: eine Datei oder (bei Serien) ein Ordner.</summary>
    private string? _target;
    private bool _targetIsFolder;
    private string? _nextFile;

    public int ExitCode { get; private set; }

    public MainForm(string? selfTestFolder)
    {
        _selfTestFolder = selfTestFolder;
        Text = "Photo3dKasten";
        Icon = Icon.ExtractAssociatedIcon(Environment.ProcessPath!);
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(1280, 860);
        MinimumSize = new Size(900, 600);
        StartPosition = FormStartPosition.CenterScreen;
        Controls.Add(_web);
        Load += async (_, _) => await StartAsync();
    }

    private async Task StartAsync()
    {
        try
        {
            var data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Photo3dKasten");
            var environment = await CoreWebView2Environment.CreateAsync(null, data);
            await _web.EnsureCoreWebView2Async(environment);
            var core = _web.CoreWebView2;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.IsZoomControlEnabled = false;
            core.Settings.AreDefaultContextMenusEnabled = false;

            // Auch das Skript des Web Workers kommt aus der EXE, daher alle Quellen.
            core.AddWebResourceRequestedFilter(Origin + "*", CoreWebView2WebResourceContext.All,
                CoreWebView2WebResourceRequestSourceKinds.All);
            core.WebResourceRequested += ServeResource;
            core.WebMessageReceived += ReceiveMessage;
            core.DownloadStarting += SaveDownload;
            core.PermissionRequested += (_, e) =>
            {
                if (e.PermissionKind == CoreWebView2PermissionKind.MultipleAutomaticDownloads)
                    e.State = CoreWebView2PermissionState.Allow;
            };
            core.NewWindowRequested += (_, e) => e.Handled = true;
            core.NavigationStarting += (_, e) => e.Cancel = !e.Uri.StartsWith(Origin, StringComparison.Ordinal);
            core.ProcessFailed += (_, e) =>
            {
                if (_selfTestFolder is not null) FinishSelfTest([$"Browserprozess beendet: {e.ProcessFailedKind}"]);
            };
            core.Navigate(Origin + "index.html" + (_selfTestFolder is null ? "" : "?selbsttest"));
        }
        catch (Exception error)
        {
            if (_selfTestFolder is not null)
            {
                FinishSelfTest([error.ToString()]);
                return;
            }
            MessageBox.Show(this, $"Die Oberfläche konnte nicht starten:\n{error.Message}", Text,
                MessageBoxButtons.OK, MessageBoxIcon.Error);
            Close();
        }
    }

    // Oberfläche aus der EXE ausliefern

    private void ServeResource(object? sender, CoreWebView2WebResourceRequestedEventArgs e)
    {
        var path = Uri.UnescapeDataString(new Uri(e.Request.Uri).AbsolutePath).TrimStart('/');
        var stream = typeof(MainForm).Assembly.GetManifestResourceStream("web/" + path);
        var environment = _web.CoreWebView2.Environment;
        e.Response = stream is null
            ? environment.CreateWebResourceResponse(null, 404, "Not Found", "")
            : environment.CreateWebResourceResponse(stream, 200, "OK", $"Content-Type: {ContentType(path)}");
    }

    private static string ContentType(string path) => Path.GetExtension(path) switch
    {
        ".html" => "text/html; charset=utf-8",
        ".js" or ".mjs" => "text/javascript; charset=utf-8",
        ".css" => "text/css; charset=utf-8",
        ".wasm" => "application/wasm",
        ".png" => "image/png",
        _ => "text/plain; charset=utf-8",
    };

    // Nachrichten der Oberfläche

    private void Send(object message) => _web.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(message));

    private void ReceiveMessage(object? sender, CoreWebView2WebMessageReceivedEventArgs e)
    {
        var message = JsonNode.Parse(e.WebMessageAsJson)!;
        string Name() => Shell.SafeName((string?)message["name"] ?? "");
        switch ((string?)message["type"])
        {
            case "hello":
                Send(new { type = "hello", hasPrusaSlicer = Shell.PrusaSlicerPath is not null });
                break;
            case "choose-file":
                // Dialoge erst nach diesem Ereignis öffnen, sonst blockiert WebView2
                BeginInvoke(() => ChooseFile(Name()));
                break;
            case "choose-folder":
                BeginInvoke(() => ChooseFolder(Name()));
                break;
            case "next-file":
                _nextFile = Name();
                Send(new { type = "ready" });
                break;
            case "reveal" when _selfTestFolder is null && _target is not null:
                Reveal((bool?)message["slicer"] ?? false);
                break;
            case "selftest":
                BeginInvoke(async () => await CaptureAndFinishAsync(
                    message["errors"]!.AsArray().Select(n => (string)n!).ToArray()));
                break;
        }
    }

    private void ChooseFile(string name)
    {
        string? path;
        if (_selfTestFolder is not null)
        {
            path = Path.Combine(_selfTestFolder, name);
        }
        else
        {
            var extension = Path.GetExtension(name).TrimStart('.');
            using var dialog = new SaveFileDialog
            {
                Title = $"Als {extension.ToUpperInvariant()} speichern",
                FileName = name,
                DefaultExt = extension,
                Filter = $"{extension.ToUpperInvariant()}-Datei|*.{extension}",
            };
            path = dialog.ShowDialog(this) == DialogResult.OK ? dialog.FileName : null;
        }
        SetTarget(path, isFolder: false);
    }

    private void ChooseFolder(string name)
    {
        var parent = _selfTestFolder;
        if (parent is null)
        {
            using var dialog = new FolderBrowserDialog
            {
                Description = "Ordner für die Serie wählen",
                UseDescriptionForTitle = true,
            };
            if (dialog.ShowDialog(this) == DialogResult.OK) parent = dialog.SelectedPath;
        }
        string? folder = null;
        if (parent is not null)
        {
            folder = Path.Combine(parent, name);
            for (var n = 2; Directory.Exists(folder); n++) folder = Path.Combine(parent, $"{name} ({n})");
            try
            {
                Directory.CreateDirectory(folder);
            }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            {
                MessageBox.Show(this, $"Der Ordner konnte nicht angelegt werden:\n{error.Message}", Text,
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
                folder = null;
            }
        }
        SetTarget(folder, isFolder: true);
    }

    private void SetTarget(string? path, bool isFolder)
    {
        _target = path;
        _targetIsFolder = isFolder;
        Send(new { type = "target", ok = path is not null, name = Path.GetFileName(path) });
    }

    // Dateien kommen als Download und landen am gewählten Ort

    private void SaveDownload(object? sender, CoreWebView2DownloadStartingEventArgs e)
    {
        e.Handled = true; // keine Download-Blase
        if (_target is null || _nextFile is null)
        {
            e.Cancel = true;
            return;
        }
        var path = _targetIsFolder ? Path.Combine(_target, _nextFile) : _target;
        _nextFile = null;
        e.ResultFilePath = path;
        var download = e.DownloadOperation;
        download.StateChanged += (_, _) =>
        {
            switch (download.State)
            {
                case CoreWebView2DownloadState.Completed:
                    Send(new { type = "saved", ok = true, message = "" });
                    break;
                case CoreWebView2DownloadState.Interrupted:
                    Send(new
                    {
                        type = "saved",
                        ok = false,
                        message = $"„{Path.GetFileName(path)}“ konnte nicht gespeichert werden ({download.InterruptReason}).",
                    });
                    break;
            }
        };
    }

    private void Reveal(bool slicer)
    {
        try
        {
            if (slicer) Shell.OpenInPrusaSlicer(_target!);
            else Shell.ShowInExplorer(_target!);
        }
        catch (Exception error)
        {
            // Die Datei ist gespeichert, nur das Anzeigen hat nicht geklappt
            MessageBox.Show(this, $"Gespeichert, aber das Öffnen hat nicht geklappt:\n{error.Message}", Text,
                MessageBoxButtons.OK, MessageBoxIcon.Information);
        }
    }

    // Selbsttest

    private async Task CaptureAndFinishAsync(string[] errors)
    {
        await Task.Delay(500);
        await using (var image = File.Create(Path.Combine(_selfTestFolder!, "Fenster.png")))
            await _web.CoreWebView2.CapturePreviewAsync(CoreWebView2CapturePreviewImageFormat.Png, image);
        FinishSelfTest(errors);
    }

    private void FinishSelfTest(string[] errors)
    {
        File.WriteAllText(Path.Combine(_selfTestFolder!, "Ergebnis.txt"),
            errors.Length == 0 ? "ok" : string.Join(Environment.NewLine, errors));
        ExitCode = errors.Length == 0 ? 0 : 1;
        Close();
    }
}
