using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace LTControlServer.Service.Dto
{
    public class OrderDto : BaseDto
    {
        /// <summary>
        /// 支付金额，多少分
        /// </summary>
        [DisplayName("订单金额（元）")]
        public string TotalFee { get; set; }

        /// <summary>
        /// 商家号
        /// </summary>
        [DisplayName("商家号")]
        public string MchId { get; set; }

        /// <summary>
        /// 交易号
        /// </summary>
        [DisplayName("交易号")]
        public string OutTradeNo { get; set; }

        /// <summary>
        /// 交易结果
        /// </summary>
        [DisplayName("交易返回值")]
        public string ResultCode { get; set; }

        /// <summary>
        /// 订单结论
        /// </summary>
        [DisplayName("交易结果")]
        public string ReturnCode { get; set; }

        /// <summary>
        /// 交易id
        /// </summary>
        [DisplayName("交易id")]
        public string TransactionId { get; set; }

        /// <summary>
        /// 微信支付中订单的详细情况
        /// </summary>
        public string OrderDetail { get; set; }

        /// <summary>
        /// 该订单是支付哪个文件
        /// </summary>
        [DisplayName("文件Id")]
        public int FileId { get; set; }

        public string FileName { get; set; }

        [DisplayName("收款用户id")]
        public int UserId { get; set; }
        [DisplayName("商品类型")]
        public int GoodsTypeId { get; set; }

        public OrderDto()
        {
            TotalFee = "";
            MchId = "";
            OutTradeNo = "";
            ResultCode = "";
            ReturnCode = "";
            TransactionId = "";
            OrderDetail = "";
            FileId = 0;
            GoodsTypeId = 0;
        }
    }
}
