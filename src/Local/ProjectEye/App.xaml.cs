using ProjectEye.Core;
using ProjectEye.Core.Service;
using System;
using System.Windows;

namespace ProjectEye
{
    /// <summary>
    /// App.xaml 的交互逻辑
    /// </summary>
    public partial class App : Application
    {

        private readonly ServiceCollection serviceCollection;
        private System.Threading.Mutex mutex;
        public delegate void AppEventHandler();
        /// <summary>
        /// 服务初始化完成时发生
        /// </summary>
        public event AppEventHandler OnServiceInitialized;
        public App()
        {
            serviceCollection = new ServiceCollection();
        }
        protected override void OnStartup(StartupEventArgs e)
        {
            base.OnStartup(e);
            //全局异常捕获
            DispatcherUnhandledException += App_DispatcherUnhandledException;

            //重复运行判断
            if (IsRuned())
            {
                //仅允许运行一次进程
                MessageBox.Show("程序已经在运行中了", "提示", MessageBoxButton.OK, MessageBoxImage.Warning);
                App.Current.Shutdown();
            }
            else
            {
                //必须按优先级依次添加
                serviceCollection.AddInstance(this);
                //后台任务
                serviceCollection.Add<BackgroundWorkerService>();
                //数据统计
                serviceCollection.Add<StatisticService>();
                //系统资源
                serviceCollection.Add<SystemResourcesService>();
                //内存缓存
                serviceCollection.Add<CacheService>();
                //配置文件
                serviceCollection.Add<ConfigService>();
                //主题
                serviceCollection.Add<ThemeService>();
                //扩展显示器
                serviceCollection.Add<ScreenService>();
                //主要
                serviceCollection.Add<MainService>();
                //托盘
                serviceCollection.Add<TrayService>();
                //休息
                serviceCollection.Add<RestService>();
                //声音
                serviceCollection.Add<SoundService>();
                //快捷键
                serviceCollection.Add<KeyboardShortcutsService>();
                //预提醒
                serviceCollection.Add<PreAlertService>();
                //番茄时钟
                serviceCollection.Add<TomatoService>();

                WindowManager.serviceCollection = serviceCollection;
                //初始化所有服务
                serviceCollection.Initialize();
                OnServiceInitialized?.Invoke();
                if (Array.IndexOf(e.Args, "--self-test") >= 0)
                    Dispatcher.BeginInvoke(new Action(RunSelfTest));
            }
        }

        private void RunSelfTest()
        {
            var resultPath = Environment.GetEnvironmentVariable("PROJECT_EYE_TEST_RESULT");
            try
            {
                var main = (MainService)serviceCollection.GetInstance(typeof(MainService).FullName);
                var rest = (RestService)serviceCollection.GetInstance(typeof(RestService).FullName);
                var config = (ConfigService)serviceCollection.GetInstance(typeof(ConfigService).FullName);
                if (main.UnconfirmedTime < TimeSpan.FromMinutes(59))
                    throw new Exception("Unclean exit gap was not recovered");
                int completed = 0;
                rest.RestCompleted += (sender, seconds) => completed++;
                WindowManager.Show("TipWindow");
                var windows = WindowManager.GetWindows("TipWindow");
                if (windows.Length == 0) throw new Exception("No reminder windows created");
                var viewModel = (ProjectEye.ViewModels.TipViewModel)windows[0].DataContext;
                viewModel.resetCommand.Execute(null);
                if (!rest.IsRunning) throw new Exception("Rest did not start");
                main.MarkRestNow();
                foreach (var window in windows)
                    if (window.IsVisible) throw new Exception("Mark rest left an overlay visible");
                if (rest.IsRunning || completed != 0 || !main.IsWorkTimerRun() || !main.LastConfirmedRest.HasValue)
                    throw new Exception("Mark rest failed to stop rest and restart work");
                config.options.General.Noreset = true;
                main.Pause();
                main.MarkRestNow();
                if (main.IsWorkTimerRun()) throw new Exception("Mark rest unexpectedly resumed paused reminders");
                System.IO.File.WriteAllText(resultPath, "passed");
                Shutdown(0);
            }
            catch (Exception error)
            {
                if (!string.IsNullOrEmpty(resultPath)) System.IO.File.WriteAllText(resultPath, error.ToString());
                Shutdown(1);
            }
        }

        private void App_DispatcherUnhandledException(object sender, System.Windows.Threading.DispatcherUnhandledExceptionEventArgs e)
        {
            //string errorMsg = "程序发生了不可预料的错误，已经将错误报告保存在程序运行目录Log文件夹下，请将错误内容提供给我们。";
            LogHelper.Error(e.Exception.ToString());
            //MessageBox.Show(errorMsg, "错误提示，程序即将退出", MessageBoxButton.OK, MessageBoxImage.Error);
            e.Handled = true;
            Shutdown();
            string exePath = System.IO.Path.Combine(AppDomain.CurrentDomain.BaseDirectory,
                "ProjectEyeBug.exe");
            ProcessHelper.Run(exePath, new string[] { "" });
        }

        #region 获取当前程序是否已运行
        /// <summary>
        /// 获取当前程序是否已运行
        /// </summary>
        private bool IsRuned()
        {
            bool ret;
            mutex = new System.Threading.Mutex(true, "projecteye", out ret);
            if (!ret)
            {
#if !DEBUG
                return true;

#endif
            }
            return false;
        }
        #endregion

    }
}
