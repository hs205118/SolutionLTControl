using LTControlServer.Entity;
using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations.Schema;
using System.Data.Entity.ModelConfiguration;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Data.Config
{
    public class DataCollectionRecordConfig : EntityTypeConfiguration<DataCollectionRecordEntity>
    {
        public DataCollectionRecordConfig()
        {
            ToTable("DataCollectionRecord");
            HasKey(item => item.Id);
            Property(item => item.Id).HasDatabaseGeneratedOption(DatabaseGeneratedOption.Identity);
        }
    }
}
