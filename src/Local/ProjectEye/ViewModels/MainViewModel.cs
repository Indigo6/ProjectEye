using ProjectEye.Core;
using ProjectEye.Core.Service;
using ProjectEye.Models;
using System;
using System.Windows;
using System.Windows.Threading;

namespace ProjectEye.ViewModels
{
    public class MainViewModel : UINotifyPropertyChanged, IViewModel
    {
        private readonly MainService main;
        private readonly ConfigService config;
        private readonly TomatoService tomato;
        private readonly DispatcherTimer refreshTimer;
        private string status;
        private string countdown;
        private string mode;

        public string Status { get { return status; } private set { status = value; OnPropertyChanged(); } }
        public string Countdown { get { return countdown; } private set { countdown = value; OnPropertyChanged(); } }
        public string Mode { get { return mode; } private set { mode = value; OnPropertyChanged(); } }

        public Command togglePauseCommand { get; private set; }
        public Command restNowCommand { get; private set; }
        public Command showStatisticsCommand { get; private set; }
        public Command showOptionsCommand { get; private set; }

        public MainViewModel(MainService main, ConfigService config, TomatoService tomato)
        {
            this.main = main;
            this.config = config;
            this.tomato = tomato;
            togglePauseCommand = new Command(_ => TogglePause());
            restNowCommand = new Command(_ => main.ShowRestPrompt());
            showStatisticsCommand = new Command(_ => ShowWindow("StatisticWindow"));
            showOptionsCommand = new Command(_ => ShowWindow("OptionsWindow"));
            refreshTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
            refreshTimer.Tick += (sender, args) => Refresh();
            refreshTimer.Start();
            Refresh();
        }

        private void TogglePause()
        {
            if (config.options.General.IsTomatoMode)
            {
                return;
            }
            if (main.IsWorkTimerRun())
            {
                main.Pause();
            }
            else
            {
                main.Resume();
            }
            Refresh();
        }

        private void ShowWindow(string name)
        {
            WindowManager.GetCreateWindow(name, false);
            WindowManager.Show(name);
        }

        private void Refresh()
        {
            double seconds;
            if (config.options.General.IsTomatoMode)
            {
                seconds = tomato.GetCountdownSeconds();
                Mode = Application.Current.TryFindResource("Lang_TomatoTimer") as string ?? "番茄时钟";
                Status = tomato.IsResting()
                    ? (Application.Current.TryFindResource("Lang_Breakingtime") as string ?? "休息时间")
                    : (Application.Current.TryFindResource("Lang_Workingtime") as string ?? "工作时间");
            }
            else
            {
                seconds = Math.Max(0, main.GetRestCountdownMinutes() * 60);
                Mode = "20-20-20";
                Status = main.IsWorkTimerRun()
                    ? (Application.Current.TryFindResource("Lang_MainRunning") as string ?? "计时中")
                    : (Application.Current.TryFindResource("Lang_MainPaused") as string ?? "已暂停");
            }
            var value = TimeSpan.FromSeconds(seconds);
            Countdown = value.TotalHours >= 1
                ? string.Format("{0:00}:{1:00}:{2:00}", (int)value.TotalHours, value.Minutes, value.Seconds)
                : string.Format("{0:00}:{1:00}", value.Minutes, value.Seconds);
        }

        public string ScreenName { get; set; }
        public Window WindowInstance { get; set; }
        public event ViewModelEventHandler ChangedEvent;

        public void OnChanged()
        {
            if (WindowInstance != null)
            {
                WindowInstance.Closed += (sender, args) => refreshTimer.Stop();
            }
            ChangedEvent?.Invoke();
        }
    }
}
