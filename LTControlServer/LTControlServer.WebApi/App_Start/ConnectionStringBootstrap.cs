using System;
using System.Configuration;
using System.Reflection;
using WebActivatorEx;

[assembly: PreApplicationStartMethod(typeof(LTControlServer.WebApi.App_Start.ConnectionStringBootstrap), "Apply")]

namespace LTControlServer.WebApi.App_Start
{
    /// <summary>
    /// 从环境变量覆盖数据库连接字符串（部署目录下的 .env 由启动脚本加载）。
    /// </summary>
    public static class ConnectionStringBootstrap
    {
        private static bool _applied;

        public static void Apply()
        {
            if (_applied)
            {
                return;
            }

            _applied = true;

            var connectionString = Environment.GetEnvironmentVariable("LTCONTROLSERVER_CONNECTION_STRING");
            if (string.IsNullOrWhiteSpace(connectionString))
            {
                var host = Environment.GetEnvironmentVariable("DB_HOST") ?? "127.0.0.1";
                var port = Environment.GetEnvironmentVariable("DB_PORT") ?? "3306";
                var user = Environment.GetEnvironmentVariable("DB_USER") ?? "root";
                var password = Environment.GetEnvironmentVariable("DB_PASSWORD") ?? "root";
                var database = Environment.GetEnvironmentVariable("DB_NAME") ?? "ltcontrol";
                connectionString =
                    $"Server={host};Port={port};Database={database};Uid={user};Pwd={password};CharSet=utf8mb4;Allow User Variables=True";
            }

            SetConnectionString("LTControlServer", connectionString, "MySql.Data.MySqlClient");
        }

        private static void SetConnectionString(string name, string connectionString, string providerName)
        {
            var settings = ConfigurationManager.ConnectionStrings[name];
            if (settings == null)
            {
                var config = ConfigurationManager.OpenExeConfiguration(ConfigurationUserLevel.None);
                config.ConnectionStrings.ConnectionStrings.Add(
                    new ConnectionStringSettings(name, connectionString, providerName));
                config.Save(ConfigurationSaveMode.Minimal);
                ConfigurationManager.RefreshSection("connectionStrings");
                return;
            }

            var readOnlyField = typeof(ConfigurationElement).GetField("_bReadOnly",
                BindingFlags.Instance | BindingFlags.NonPublic);
            if (readOnlyField != null)
            {
                readOnlyField.SetValue(settings, false);
            }

            settings.ConnectionString = connectionString;
            if (!string.IsNullOrEmpty(providerName))
            {
                settings.ProviderName = providerName;
            }

            if (readOnlyField != null)
            {
                readOnlyField.SetValue(settings, true);
            }
        }
    }
}
