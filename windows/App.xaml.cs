using System.Windows;

namespace LiteUnzip;

public partial class App : Application
{
    private void Application_Startup(object sender, StartupEventArgs e)
    {
        var main = new MainWindow(e.Args);
        MainWindow = main;
        main.Show();
    }
}
