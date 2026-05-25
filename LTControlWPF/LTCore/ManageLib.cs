using LTCore.Model;
using System.Runtime.InteropServices;

namespace LTCore
{
    public class ManageLib
    {
        protected static Manage _Manage { get; set; } = null;

        // 先定义 native 回调的 delegate（注意调用约定 __stdcall）
        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        public delegate bool FuncPortInsertRemoveDelegate(ModelPortInsertRemovParam param);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        public delegate bool FuncDataRecvDelegate(ModelNewDataParam param);

        [UnmanagedFunctionPointer(CallingConvention.StdCall)]
        public delegate void ActionMessageDelegate(EnumMessageType type, [MarshalAs(UnmanagedType.LPStr)] string msg);

        #region CreateManage
        // 这里封装一个导出函数，让 C++ 传回调函数指针
        [UnmanagedCallersOnly(EntryPoint = "CreateManage")]
        public static IntPtr CreateManage(IntPtr ptrFunc1, IntPtr ptrFunc2, IntPtr ptrAction)
        {
            // 把函数指针转换成托管委托
            var func1 = Marshal.GetDelegateForFunctionPointer<FuncPortInsertRemoveDelegate>(ptrFunc1);
            var func2 = Marshal.GetDelegateForFunctionPointer<FuncDataRecvDelegate>(ptrFunc2);
            var action = Marshal.GetDelegateForFunctionPointer<ActionMessageDelegate>(ptrAction);

            // 把 native 委托包装成 Func<>/Action<>，然后 new Manage
            Func<ModelPortInsertRemovParam, bool> managedFunc1 = param => func1(param);
            Func<ModelNewDataParam, bool> managedFunc2 = param => func2(param);
            Action<EnumMessageType, string> managedAction = (t, s) => action(t, s);

            _Manage = new Manage(managedFunc1, managedFunc2, managedAction);

            // 把对象 GCHandle，返回 IntPtr 给 C++
            var handle = GCHandle.Alloc(_Manage);
            return GCHandle.ToIntPtr(handle);
        }
        #endregion

        #region Start
        [UnmanagedCallersOnly(EntryPoint = "Start")]
        public static bool Start(IntPtr managePtr, IntPtr startParamPtr, IntPtr actionScanFinishPtr)
        {
            try
            {
                var handleManage = GCHandle.FromIntPtr(managePtr);
                Manage manage = (Manage)handleManage.Target;
                
                var handleParam = GCHandle.FromIntPtr(startParamPtr);

                // 把C++传进来的回调转换成委托
                Action actionScanFinish = null;
                if (actionScanFinishPtr != IntPtr.Zero)
                {
                    actionScanFinish = Marshal.GetDelegateForFunctionPointer<Action>(actionScanFinishPtr);
                }
                string strFilePath = "";
                if (startParamPtr != IntPtr.Zero)
                {
                    strFilePath = Marshal.PtrToStringAnsi(startParamPtr);
                }
                return manage.Start(strFilePath, actionScanFinish);
                
            }
            catch (Exception ex)
            {
                return false;
            }
        }
        #endregion
    }
}
