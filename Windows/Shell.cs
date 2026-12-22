using System.Diagnostics;

namespace Photo3dKasten;

/// <summary>Öffnet Dateien im Explorer und in PrusaSlicer.</summary>
internal static class Shell
{
    public static string? PrusaSlicerPath { get; } = FindPrusaSlicer();

    private static string? FindPrusaSlicer()
    {
        var roots = new[] { Environment.SpecialFolder.ProgramFiles, Environment.SpecialFolder.ProgramFilesX86 }
            .Select(Environment.GetFolderPath)
            .Append(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"))
            .Where(root => root.Length > 0);
        return roots
            .SelectMany(root => new[] { Path.Combine(root, "Prusa3D", "PrusaSlicer"), Path.Combine(root, "PrusaSlicer") })
            .Select(folder => Path.Combine(folder, "prusa-slicer.exe"))
            .FirstOrDefault(File.Exists);
    }

    public static void Open(string target) =>
        Process.Start(new ProcessStartInfo(target) { UseShellExecute = true })?.Dispose();

    public static void OpenInPrusaSlicer(string file)
    {
        if (PrusaSlicerPath is null) return;
        Process.Start(new ProcessStartInfo(PrusaSlicerPath) { ArgumentList = { file } })?.Dispose();
    }

    public static void ShowInExplorer(string path)
    {
        if (Directory.Exists(path)) Open(path);
        else Process.Start("explorer.exe", $"/select,\"{path}\"")?.Dispose();
    }

    /// <summary>Dateiname, den Windows annimmt.</summary>
    public static string SafeName(string name)
    {
        var cleaned = string.Join("-", name.Split(Path.GetInvalidFileNameChars())).Trim().TrimEnd('.');
        return cleaned.Length > 0 ? cleaned : "Lithophanie";
    }
}
