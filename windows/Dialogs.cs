using System.Windows;
using System.Windows.Controls;

namespace LiteUnzip;

public static class Dialogs
{
    public static string? AskPassword(Window owner, string fileName, bool isRetry)
    {
        var win = new Window
        {
            Title = isRetry ? "密码错误，请重试" : "输入解压密码",
            Width = 360,
            Height = 165,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            ResizeMode = ResizeMode.NoResize,
            Owner = owner
        };

        var panel = new StackPanel { Margin = new Thickness(18) };
        panel.Children.Add(new TextBlock
        {
            Text = fileName,
            TextTrimming = TextTrimming.CharacterEllipsis,
            Margin = new Thickness(0, 0, 0, 10)
        });

        var pwBox = new PasswordBox { Height = 28, Margin = new Thickness(0, 0, 0, 14) };
        panel.Children.Add(pwBox);

        var btnPanel = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var cancelBtn = new Button { Content = "取消", Width = 72, Height = 28, Margin = new Thickness(0, 0, 8, 0), IsCancel = true };
        var okBtn = new Button { Content = "解压", Width = 72, Height = 28, IsDefault = true };
        okBtn.Click += (_, _) => { win.DialogResult = true; win.Close(); };

        btnPanel.Children.Add(cancelBtn);
        btnPanel.Children.Add(okBtn);
        panel.Children.Add(btnPanel);

        win.Content = panel;
        win.Loaded += (_, _) => pwBox.Focus();
        return win.ShowDialog() == true ? pwBox.Password : null;
    }

    public static (string Format, string? Password)? AskCompressOptions(Window owner, int itemCount, bool supports7z)
    {
        var win = new Window
        {
            Title = $"压缩 {itemCount} 个项目",
            Width = 380,
            Height = 205,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            ResizeMode = ResizeMode.NoResize,
            Owner = owner
        };

        var panel = new StackPanel { Margin = new Thickness(18) };
        panel.Children.Add(new TextBlock
        {
            Text = "自动排除 .DS_Store 与 __MACOSX 垃圾文件",
            Foreground = System.Windows.Media.Brushes.Gray,
            FontSize = 12,
            Margin = new Thickness(0, 0, 0, 12)
        });

        var fmtRow = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 0, 0, 10) };
        fmtRow.Children.Add(new TextBlock { Text = "格式：", VerticalAlignment = VerticalAlignment.Center, Width = 52 });
        var rbZip = new RadioButton { Content = "ZIP", IsChecked = true, Margin = new Thickness(0, 0, 18, 0), VerticalAlignment = VerticalAlignment.Center };
        var rb7z = new RadioButton { Content = "7Z", IsEnabled = supports7z, VerticalAlignment = VerticalAlignment.Center };
        fmtRow.Children.Add(rbZip);
        fmtRow.Children.Add(rb7z);
        panel.Children.Add(fmtRow);

        var pwRow = new DockPanel { Margin = new Thickness(0, 0, 0, 16) };
        var pwLbl = new TextBlock { Text = "密码：", VerticalAlignment = VerticalAlignment.Center, Width = 52 };
        DockPanel.SetDock(pwLbl, Dock.Left);
        var pwBox = new PasswordBox { Height = 28, ToolTip = "留空则不加密" };
        pwRow.Children.Add(pwLbl);
        pwRow.Children.Add(pwBox);
        panel.Children.Add(pwRow);

        var btnPanel = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        var cancelBtn = new Button { Content = "取消", Width = 76, Height = 28, Margin = new Thickness(0, 0, 8, 0), IsCancel = true };
        var okBtn = new Button { Content = "开始压缩", Width = 86, Height = 28, IsDefault = true };
        okBtn.Click += (_, _) => { win.DialogResult = true; win.Close(); };

        btnPanel.Children.Add(cancelBtn);
        btnPanel.Children.Add(okBtn);
        panel.Children.Add(btnPanel);

        win.Content = panel;
        if (win.ShowDialog() == true)
        {
            var fmt = rb7z.IsChecked == true ? "7z" : "zip";
            var pw = string.IsNullOrEmpty(pwBox.Password) ? null : pwBox.Password;
            return (fmt, pw);
        }
        return null;
    }
}
