namespace LTCore
{
    public class CoreBase
    {
        protected Action<EnumMessageType,string> _ActionLog {  get; set; }
        public CoreBase(Action<EnumMessageType,string> actionLog) 
        {
            _ActionLog = actionLog;
        }

        protected void ActionInfo(string strMsg)
        {
            if (_ActionLog != null) 
            {
                _ActionLog(EnumMessageType.E_INFO, strMsg);
            }
        }

        protected void ActionLog(string strMsg)
        {
            if (_ActionLog != null)
            {
                _ActionLog(EnumMessageType.E_LOGER, strMsg);
            }
        }

        protected void ActionError(string strMsg)
        {
            if (_ActionLog != null)
            {
                _ActionLog(EnumMessageType.E_ERROR, strMsg);
            }
        }

        protected void ActionWarning(string strMsg)
        {
            if (_ActionLog != null)
            {
                _ActionLog(EnumMessageType.E_WARN, strMsg);
            }
        }
    }

    /// <summary>
    /// 消息类型
    /// </summary>
    public enum EnumMessageType
    {
        E_INFO,
        E_WARN, 
        E_ERROR,
        /// <summary>
        /// 只显示到日志
        /// </summary>
        E_LOGER
    }
}
