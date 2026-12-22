using Microsoft.Web.WebView2.Core;

namespace Photo3dKasten;

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        string? selfTestFolder = args is ["--selbsttest", var folder] ? Path.GetFullPath(folder) : null;

        if (!HasWebView2())
        {
            const string url = "https://go.microsoft.com/fwlink/p/?LinkId=2124703";
            var answer = MessageBox.Show(
                "Photo3dKasten braucht die kostenlose „WebView2-Laufzeit“ von Microsoft. Unter Windows 11 und den meisten Windows-10-Rechnern ist sie schon da, hier fehlt sie.\n\nJetzt bei Microsoft herunterladen? Danach Photo3dKasten noch einmal starten.",
                "Photo3dKasten", MessageBoxButtons.YesNo, MessageBoxIcon.Information);
            if (answer == DialogResult.Yes) Shell.Open(url);
            return 1;
        }

        using var form = new MainForm(selfTestFolder);
        Application.Run(form);
        return form.ExitCode;
    }

    private static bool HasWebView2()
    {
        try
        {
            return !string.IsNullOrEmpty(CoreWebView2Environment.GetAvailableBrowserVersionString());
        }
        catch (WebView2RuntimeNotFoundException)
        {
            return false;
        }
    }
}
