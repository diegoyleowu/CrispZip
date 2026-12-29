using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Media;
using Microsoft.Win32;

namespace LiteUnzip;

public partial class MainWindow : Window
{
    private string? _currentArchive;
    private string? _lastOutput;
    private readonly string[] _startupArgs;

    public MainWindow(string[] args)
    {
        InitializeComponent();
        _startupArgs = args;
        var has7z = ArchiveEngine.FindSevenZip() != null;
        StatusText.Text = has7z ? "7-Zip + tar 引擎就绪" : "系统 tar 引擎就绪（建议同目录放置 7z.exe）";
        Loaded += MainWindow_Loaded;
    }

    private void MainWindow_Loaded(object sender, RoutedEventArgs e)
    {
        var validPaths = _startupArgs.Where(p => File.Exists(p) || Directory.Exists(p)).ToArray();
        if (validPaths.Length > 0)
        {
            HandleIncomingPaths(validPaths);
        }
    }

    private void SetBusy(bool busy, string msg)
    {
        BusyBar.Visibility = busy ? Visibility.Visible : Visibility.Collapsed;
        StatusText.Text = msg;
    }

    private void Window_DragOver(object sender, DragEventArgs e)
    {
        if (e.Data.GetDataPresent(DataFormats.FileDrop))
        {
            e.Effects = DragDropEffects.Copy;
            DropBorder.BorderBrush = new SolidColorBrush(Color.FromRgb(37, 99, 235));
            DropBorder.Background = new SolidColorBrush(Color.FromRgb(239, 246, 255));
        }
        else
        {
            e.Effects = DragDropEffects.None;
        }
        e.Handled = true;
    }

    private void Window_Drop(object sender, DragEventArgs e)
    {
        DropBorder.BorderBrush = new SolidColorBrush(Color.FromRgb(185, 194, 207));
        DropBorder.Background = Brushes.White;

        if (e.Data.GetDataPresent(DataFormats.FileDrop) && e.Data.GetData(DataFormats.FileDrop) is string[] files && files.Length > 0)
        {
            HandleIncomingPaths(files);
        }
    }

    private void OpenArchive_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Title = "选择要解压或预览的压缩包",
            Multiselect = true,
            Filter = "所有压缩包|*.zip;*.rar;*.7z;*.tar;*.gz;*.tgz;*.bz2;*.xz;*.iso;*.cab|所有文件|*.*"
        };
        if (dlg.ShowDialog(this) == true && dlg.FileNames.Length > 0)
            HandleIncomingPaths(dlg.FileNames);
    }

    private void CompressFiles_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Title = "选择要压缩的文件（也可直接拖入文件夹）",
            Multiselect = true,
            Filter = "所有文件|*.*"
        };
        if (dlg.ShowDialog(this) == true && dlg.FileNames.Length > 0)
            StartCompress(dlg.FileNames);
    }

    private void ExtractHere_Click(object sender, RoutedEventArgs e)
    {
        if (_currentArchive == null) return;
        var parent = Path.GetDirectoryName(_currentArchive) ?? Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
        _ = RunExtractAsync(_currentArchive, parent, null);
    }

    private void ExtractTo_Click(object sender, RoutedEventArgs e)
    {
        if (_currentArchive == null) return;
        var dlg = new OpenFolderDialog { Title = "选择解压目标文件夹" };
        if (dlg.ShowDialog(this) == true)
            _ = RunExtractAsync(_currentArchive, dlg.FolderName, null);
    }

    private void Reveal_Click(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrEmpty(_lastOutput)) return;
        Process.Start(new ProcessStartInfo("explorer.exe", $"/select,\"{_lastOutput}\"") { UseShellExecute = true });
    }

    private void HandleIncomingPaths(string[] paths)
    {
        var archives = paths.Where(ArchiveEngine.IsArchive).ToArray();
        if (archives.Length == paths.Length)
        {
            if (archives.Length == 1)
            {
                _currentArchive = archives[0];
                ExtractHereBtn.Visibility = Visibility.Visible;
                ExtractToBtn.Visibility = Visibility.Visible;
                _ = LoadPreviewAsync(_currentArchive, null);
                if (AutoExtractCheck.IsChecked == true)
                {
                    var parent = Path.GetDirectoryName(_currentArchive) ?? Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
                    _ = RunExtractAsync(_currentArchive, parent, null);
                }
            }
            else
            {
                _ = RunBatchExtractAsync(archives);
            }
        }
        else
        {
            StartCompress(paths);
        }
    }

    private async Task LoadPreviewAsync(string archivePath, string? password)
    {
        try
        {
            var items = await Task.Run(() => ArchiveEngine.ListContents(archivePath, password));
            EntriesList.ItemsSource = items;
            if (BusyBar.Visibility != Visibility.Visible)
                StatusText.Text = $"{Path.GetFileName(archivePath)}（共 {items.Count} 项）";
        }
        catch
        {
            EntriesList.ItemsSource = null;
        }
    }

    private async Task RunExtractAsync(string archivePath, string targetParentDir, string? password)
    {
        var name = Path.GetFileName(archivePath);
        SetBusy(true, $"正在解压 {name}…");
        RevealBtn.Visibility = Visibility.Collapsed;

        try
        {
            var outPath = await Task.Run(() => ArchiveEngine.Extract(archivePath, targetParentDir, password));
            _lastOutput = outPath;
            RevealBtn.Visibility = Visibility.Visible;
            SetBusy(false, $"解压完成 → {Path.GetFileName(outPath)}");
            if (EntriesList.ItemsSource == null)
                _ = LoadPreviewAsync(archivePath, password);
        }
        catch (ArchivePasswordRequiredException pex)
        {
            SetBusy(false, pex.Message);
            var pw = Dialogs.AskPassword(this, name, pex.IsRetry);
            if (pw != null)
                await RunExtractAsync(archivePath, targetParentDir, pw);
        }
        catch (Exception ex)
        {
            SetBusy(false, $"解压失败：{ex.Message}");
            MessageBox.Show(this, ex.Message, "解压失败", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    private async Task RunBatchExtractAsync(string[] archives)
    {
        SetBusy(true, $"正在批量解压 {archives.Length} 个压缩包…");
        RevealBtn.Visibility = Visibility.Collapsed;
        var errors = new List<string>();
        string? lastOut = null;

        for (int i = 0; i < archives.Length; i++)
        {
            var path = archives[i];
            StatusText.Text = $"正在解压 ({i + 1}/{archives.Length})：{Path.GetFileName(path)}";
            try
            {
                var parent = Path.GetDirectoryName(path) ?? Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
                lastOut = await Task.Run(() => ArchiveEngine.Extract(path, parent, null));
            }
            catch (Exception ex)
            {
                errors.Add($"{Path.GetFileName(path)}: {ex.Message}");
            }
        }

        _lastOutput = lastOut;
        RevealBtn.Visibility = lastOut != null ? Visibility.Visible : Visibility.Collapsed;
        if (errors.Count == 0)
            SetBusy(false, $"批量解压完成（共 {archives.Length} 个）");
        else
        {
            SetBusy(false, $"完成，但有 {errors.Count} 个失败");
            MessageBox.Show(this, string.Join("\n", errors), "部分解压失败", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    private async void StartCompress(string[] paths)
    {
        var opts = Dialogs.AskCompressOptions(this, paths.Length, ArchiveEngine.FindSevenZip() != null);
        if (opts == null) return;

        SetBusy(true, $"正在压缩为 .{opts.Value.Format}…");
        RevealBtn.Visibility = Visibility.Collapsed;
        try
        {
            var outPath = await Task.Run(() => ArchiveEngine.Compress(paths, opts.Value.Format, opts.Value.Password));
            var sizeStr = ArchiveEngine.FormatSize(new FileInfo(outPath).Length);
            _lastOutput = outPath;
            RevealBtn.Visibility = Visibility.Visible;
            SetBusy(false, $"压缩完成 → {Path.GetFileName(outPath)}（{sizeStr}）");
        }
        catch (Exception ex)
        {
            SetBusy(false, $"压缩失败：{ex.Message}");
            MessageBox.Show(this, ex.Message, "压缩失败", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }
}
