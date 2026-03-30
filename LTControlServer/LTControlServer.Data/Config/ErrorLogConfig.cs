// 修改时间：2026-03-30  修改原因：新增错误日志表的EF配置
using LTControlServer.Entity;
using System.ComponentModel.DataAnnotations.Schema;
using System.Data.Entity.ModelConfiguration;

namespace LTControlServer.Data.Config
{
    public class ErrorLogConfig : EntityTypeConfiguration<ErrorLogEntity>
    {
        public ErrorLogConfig()
        {
            ToTable("ErrorLog");
            HasKey(item => item.Id);
            Property(item => item.Id).HasDatabaseGeneratedOption(DatabaseGeneratedOption.Identity);
            Property(item => item.FileName).HasMaxLength(500);
            Property(item => item.FilePath).HasMaxLength(1000);
            Property(item => item.Remark).HasMaxLength(2000);
            Property(item => item.ProcessedRemark).HasMaxLength(2000);
        }
    }
}
