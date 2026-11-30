using System;
using System.Windows.Threading;

namespace ProjectEye.Core.Service
{
    public class RestService : IService
    {
        /// <summary>
        /// 计时器
        /// </summary>
        private readonly DispatcherTimer timer;

        private int timed = 0;

        /// <summary>
        /// 倒计时更改时发生
        /// </summary>
        public event RestEventHandler TimeChanged;
        /// <summary>
        /// 休息结束时发生
        /// </summary>
        public event RestEventHandler RestCompleted;
        /// <summary>
        /// 进入休息状态时发生
        /// </summary>
        public event RestEventHandler RestStart;
        private readonly ConfigService config;
        private readonly MainService main;
        public RestService(
            ConfigService config,
            MainService main)
        {
            this.config = config;
            this.main = main;
            main.OnRestMarked += (sender, args) => Abort();
            //初始化计时器
            timer = new DispatcherTimer();
            timer.Tick += new EventHandler(timer_Tick);
            timer.Interval = new TimeSpan(0, 0, 1);

        }



        public int DurationSeconds { get; private set; }

        internal bool IsRunning { get { return timer.IsEnabled; } }

        public void Init()
        {
        }
        /// <summary>
        /// 开始休息
        /// </summary>
        public void Start()
        {
            DurationSeconds = main.RecommendedRestSeconds;
            timed = DurationSeconds;
            timer.Start();
            RestStart?.Invoke(this, timed);
        }
        /// <summary>
        /// 中断休息，不触发完成事件
        /// </summary>
        public void Abort()
        {
            if (!timer.IsEnabled)
            {
                return;
            }
            timer.Stop();
            timed = config.options.General.RestTime;
            WindowManager.Hide("TipWindow");
        }
        /// <summary>
        /// 暂停休息，保留剩余时间
        /// </summary>
        public void Pause()
        {
            timer.Stop();
        }
        /// <summary>
        /// 恢复暂停的休息
        /// </summary>
        public void Resume()
        {
            if (timed <= 0 || timer.IsEnabled)
            {
                return;
            }
            timer.Start();
        }
        /// <summary>
        /// 用户确认休息结束后继续下一轮
        /// </summary>
        public void ConfirmRestCompleted()
        {
            timer.Stop();
            timed = config.options.General.RestTime;
            main.ReStartWorkTimerWatch();
            OnResetCompleted();
        }
        private void timer_Tick(object sender, EventArgs e)
        {
            timed--;
            if (timed <= 0)
            {
                timed = 0;
                timer.Stop();
                OnTimeChanged();
            }
            else
            {
                OnTimeChanged();
            }
        }
        private void OnTimeChanged()
        {
            TimeChanged?.Invoke(this, timed);
        }
        private void OnResetCompleted()
        {
            RestCompleted?.Invoke(this, 0);
        }


    }
}
