using System.Diagnostics;
using System.IO;
using System.Text;

namespace LiteUnzip;

public record ArchiveEntry(string DisplayName, string RawPath, string SizeText, long Size, bool IsDir);

public class ArchivePasswordRequiredException : Exception
{
    public bool IsRetry { get; }
    public ArchivePasswordRequiredException(bool isRetry)
        : base(isRetry ? "密码错误，请重新输入" : "该压缩包已加密，请输入密码")
    {
        IsRetry = isRetry;
    }
}

public static class ArchiveEngine
{
    private static readonly HashSet<string> ArchiveExts = new(StringComparer.OrdinalIgnoreCase)
    {
        ".zip", ".rar", ".7z", ".tar", ".gz", ".tgz", ".bz2", ".tbz", ".tbz2",
        ".xz", ".txz", ".zst", ".tzst", ".iso", ".cab", ".lzma", ".cpio", ".cbz", ".cbr"
    };

    public static string? FindSevenZip()
    {
        var baseDir = AppContext.BaseDirectory;
        var candidates = new[]
        {
            Path.Combine(baseDir, "7z.exe"),
            Path.Combine(baseDir, "7za.exe"),
            Path.Combine(baseDir, "bin", "7z.exe"),
            @"C:\Program Files\7-Zip\7z.exe",
            @"C:\Program Files (x86)\7-Zip\7z.exe"
        };
        return candidates.FirstOrDefault(File.Exists);
    }

    public static bool IsArchive(string path)
    {
        if (Directory.Exists(path)) return false;
        var lower = Path.GetFileName(path).ToLowerInvariant();
        if (lower.EndsWith(".tar.gz") || lower.EndsWith(".tar.bz2") || lower.EndsWith(".tar.xz") || lower.EndsWith(".tar.zst"))
            return true;
        return ArchiveExts.Contains(Path.GetExtension(path));
    }

    public static bool IsTarCompound(string path)
    {
        var lower = Path.GetFileName(path).ToLowerInvariant();
        return lower.EndsWith(".tar.gz") || lower.EndsWith(".tgz") ||
               lower.EndsWith(".tar.bz2") || lower.EndsWith(".tbz2") || lower.EndsWith(".tbz") ||
               lower.EndsWith(".tar.xz") || lower.EndsWith(".txz") ||
               lower.EndsWith(".tar.zst") || lower.EndsWith(".tzst") ||
               lower.EndsWith(".tar");
    }

    public static string StrippedBaseName(string filePath)
    {
        var name = Path.GetFileName(filePath);
        var lower = name.ToLowerInvariant();
        foreach (var suffix in new[] { ".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst" })
        {
            if (lower.EndsWith(suffix))
                return name[..^suffix.Length];
        }
        var stem = Path.GetFileNameWithoutExtension(name);
        return string.IsNullOrWhiteSpace(stem) ? "解压结果" : stem;
    }

    public static string FormatSize(long bytes)
    {
        string[] units = ["B", "KB", "MB", "GB", "TB"];
        double val = bytes;
        int idx = 0;
        while (val >= 1024 && idx < units.Length - 1)
        {
            val /= 1024;
            idx++;
        }
        return idx == 0 ? $"{bytes} B" : $"{val:0.#} {units[idx]}";
    }

    private static (int Code, string StdOut, string StdErr) RunProcess(string exe, IEnumerable<string> args, string? cwd = null)
    {
        var psi = new ProcessStartInfo
        {
            FileName = exe,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };
        if (!string.IsNullOrEmpty(cwd))
            psi.WorkingDirectory = cwd;
        foreach (var a in args)
            psi.ArgumentList.Add(a);

        using var proc = Process.Start(psi) ?? throw new InvalidOperationException($"无法启动 {exe}");
        var outTask = proc.StandardOutput.ReadToEndAsync();
        var errTask = proc.StandardError.ReadToEndAsync();
        proc.WaitForExit();
        return (proc.ExitCode, outTask.Result, errTask.Result);
    }

    public static List<ArchiveEntry> ListContents(string archivePath, string? password = null)
    {
        if (IsTarCompound(archivePath))
        {
            var (code, stdout, stderr) = RunProcess("tar.exe", ["-tf", archivePath]);
            if (code != 0)
                throw new Exception(string.IsNullOrWhiteSpace(stderr) ? "无法读取压缩包内容" : stderr.Trim());

            return stdout.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries)
                .Where(p => !p.StartsWith("__MACOSX") && !p.EndsWith(".DS_Store"))
                .Select(p =>
                {
                    var isDir = p.EndsWith('/') || p.EndsWith('\\');
                    return new ArchiveEntry((isDir ? "📁 " : "📄 ") + p, p, isDir ? "—" : "", 0, isDir);
                })
                .ToList();
        }

        var sz = FindSevenZip();
        if (sz != null)
        {
            var args = new List<string> { "l", "-slt", "-ba", "-sccUTF-8", password != null ? $"-p{password}" : "-p", archivePath };
            var (code, stdout, stderr) = RunProcess(sz, args);
            var combined = (stdout + "\n" + stderr).ToLowerInvariant();
            if (code != 0 && (combined.Contains("wrong password") || combined.Contains("can not open encrypted archive")))
                throw new ArchivePasswordRequiredException(password != null);

            var list = new List<ArchiveEntry>();
            string? curPath = null;
            long curSize = 0;
            bool curIsDir = false;

            void Flush()
            {
                if (!string.IsNullOrEmpty(curPath) && !curPath.StartsWith("__MACOSX") && !curPath.EndsWith(".DS_Store"))
                {
                    list.Add(new ArchiveEntry(
                        (curIsDir ? "📁 " : "📄 ") + curPath,
                        curPath,
                        curIsDir ? "—" : FormatSize(curSize),
                        curSize,
                        curIsDir
                    ));
                }
                curPath = null;
                curSize = 0;
                curIsDir = false;
            }

            foreach (var raw in stdout.Split(['\r', '\n']))
            {
                var line = raw.Trim();
                if (line.Length == 0)
                {
                    Flush();
                    continue;
                }
                if (line.StartsWith("Path = ")) curPath = line[7..];
                else if (line.StartsWith("Size = ") && long.TryParse(line[7..], out var s)) curSize = s;
                else if (line.StartsWith("Folder = ")) curIsDir = line == "Folder = +";
                else if (line.StartsWith("Attributes = ") && line.Contains('D')) curIsDir = true;
            }
            Flush();
            if (list.Count > 0) return list;
        }

        // Fallback to Windows built-in tar.exe
        var (tCode, tOut, tErr) = RunProcess("tar.exe", ["-tf", archivePath]);
        if (tCode != 0)
            throw new Exception(string.IsNullOrWhiteSpace(tErr) ? "无法读取压缩包内容" : tErr.Trim());

        return tOut.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries)
            .Where(p => !p.StartsWith("__MACOSX") && !p.EndsWith(".DS_Store"))
            .Select(p =>
            {
                var isDir = p.EndsWith('/') || p.EndsWith('\\');
                return new ArchiveEntry((isDir ? "📁 " : "📄 ") + p, p, isDir ? "—" : "", 0, isDir);
            })
            .ToList();
    }

    public static string GetUniquePath(string parentDir, string preferredName)
    {
        var candidate = Path.Combine(parentDir, preferredName);
        if (!File.Exists(candidate) && !Directory.Exists(candidate))
            return candidate;

        var ext = Path.GetExtension(preferredName);
        var stem = Path.GetFileNameWithoutExtension(preferredName);
        int idx = 2;
        while (File.Exists(candidate) || Directory.Exists(candidate))
        {
            var nextName = string.IsNullOrEmpty(ext) ? $"{stem} ({idx})" : $"{stem} ({idx}){ext}";
            candidate = Path.Combine(parentDir, nextName);
            idx++;
        }
        return candidate;
    }

    public static string Extract(string archivePath, string parentDir, string? password = null)
    {
        var tmpDir = Path.Combine(parentDir, $".liteunzip_tmp_{Guid.NewGuid():N}"[..24]);
        Directory.CreateDirectory(tmpDir);
        bool succeeded = false;

        try
        {
            if (IsTarCompound(archivePath))
            {
                var (code, _, stderr) = RunProcess("tar.exe", ["-xf", archivePath, "-C", tmpDir]);
                if (code != 0)
                    throw new Exception(string.IsNullOrWhiteSpace(stderr) ? $"解压失败（错误码 {code}）" : stderr.Trim());
            }
            else
            {
                var sz = FindSevenZip();
                if (sz != null)
                {
                    var args = new List<string> { "x", "-y", "-sccUTF-8", $"-o{tmpDir}", password != null ? $"-p{password}" : "-p", archivePath };
                    var (code, stdout, stderr) = RunProcess(sz, args);
                    var combined = (stdout + "\n" + stderr).ToLowerInvariant();
                    if (code != 0)
                    {
                        if (combined.Contains("wrong password") || combined.Contains("can not open encrypted archive") || combined.Contains("encrypted"))
                            throw new ArchivePasswordRequiredException(password != null);
                        throw new Exception(string.IsNullOrWhiteSpace(stderr) ? $"解压失败（错误码 {code}）" : stderr.Trim());
                    }
                }
                else
                {
                    var (code, _, stderr) = RunProcess("tar.exe", ["-xf", archivePath, "-C", tmpDir]);
                    if (code != 0)
                    {
                        var low = stderr.ToLowerInvariant();
                        if (low.Contains("passphrase") || low.Contains("encrypted") || low.Contains("password"))
                            throw new ArchivePasswordRequiredException(password != null);
                        throw new Exception(string.IsNullOrWhiteSpace(stderr) ? "解压失败，未找到 7z.exe 且系统 tar 不支持此格式" : stderr.Trim());
                    }
                }
            }

            // Clean __MACOSX
            var macJunk = Path.Combine(tmpDir, "__MACOSX");
            if (Directory.Exists(macJunk))
            {
                try { Directory.Delete(macJunk, true); } catch { }
            }

            // Smart unwrap
            var topEntries = Directory.GetFileSystemEntries(tmpDir)
                .Where(e =>
                {
                    var n = Path.GetFileName(e);
                    return !n.Equals(".DS_Store", StringComparison.OrdinalIgnoreCase) &&
                           !n.Equals("__MACOSX", StringComparison.OrdinalIgnoreCase);
                })
                .ToList();

            string finalPath;
            if (topEntries.Count == 1)
            {
                var only = topEntries[0];
                finalPath = GetUniquePath(parentDir, Path.GetFileName(only));
                if (Directory.Exists(only))
                    Directory.Move(only, finalPath);
                else
                    File.Move(only, finalPath);
                try { Directory.Delete(tmpDir, true); } catch { }
            }
            else
            {
                finalPath = GetUniquePath(parentDir, StrippedBaseName(archivePath));
                Directory.Move(tmpDir, finalPath);
            }

            succeeded = true;
            return finalPath;
        }
        finally
        {
            if (!succeeded && Directory.Exists(tmpDir))
            {
                try { Directory.Delete(tmpDir, true); } catch { }
            }
        }
    }

    public static string Compress(string[] paths, string format, string? password = null)
    {
        if (paths.Length == 0)
            throw new Exception("没有可压缩的文件");

        var first = paths[0].TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        var parentDir = Path.GetDirectoryName(first) ?? Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
        var baseName = paths.Length == 1
            ? (Directory.Exists(first) ? Path.GetFileName(first) : Path.GetFileNameWithoutExtension(first))
            : "归档";
        if (string.IsNullOrWhiteSpace(baseName)) baseName = "归档";

        var outPath = GetUniquePath(parentDir, $"{baseName}.{format}");
        var relNames = paths.Select(p => Path.GetFileName(p.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar))).ToList();

        var sz = FindSevenZip();
        if (sz != null)
        {
            var args = new List<string> { "a", "-sccUTF-8" };
            if (format == "zip") args.Add("-tzip");
            else if (format == "7z") { args.Add("-t7z"); args.Add("-mhe=on"); }

            if (!string.IsNullOrEmpty(password))
                args.Add($"-p{password}");

            args.Add("-xr!.DS_Store");
            args.Add("-xr!__MACOSX");
            args.Add(outPath);
            args.AddRange(relNames);

            var (code, _, stderr) = RunProcess(sz, args, parentDir);
            if (code != 0)
                throw new Exception(string.IsNullOrWhiteSpace(stderr) ? $"压缩失败（错误码 {code}）" : stderr.Trim());
            return outPath;
        }

        // Fallback to Windows built-in tar.exe for zip
        var tarArgs = new List<string> { "-a", "-cf", outPath };
        tarArgs.AddRange(relNames);
        var (tCode, _, tErr) = RunProcess("tar.exe", tarArgs, parentDir);
        if (tCode != 0)
            throw new Exception(string.IsNullOrWhiteSpace(tErr) ? $"压缩失败（错误码 {tCode}）" : tErr.Trim());
        return outPath;
    }
}
