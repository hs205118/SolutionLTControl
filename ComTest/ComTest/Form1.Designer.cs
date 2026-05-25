namespace ComTest
{
    partial class Form1
    {
        /// <summary>
        /// 必需的设计器变量。
        /// </summary>
        private System.ComponentModel.IContainer components = null;

        /// <summary>
        /// 清理所有正在使用的资源。
        /// </summary>
        /// <param name="disposing">如果应释放托管资源，为 true；否则为 false。</param>
        protected override void Dispose(bool disposing)
        {
            if (disposing && (components != null))
            {
                components.Dispose();
            }
            base.Dispose(disposing);
        }

        #region Windows 窗体设计器生成的代码

        /// <summary>
        /// 设计器支持所需的方法 - 不要修改
        /// 使用代码编辑器修改此方法的内容。
        /// </summary>
        private void InitializeComponent()
        {
            this.lvData = new System.Windows.Forms.ListView();
            this.comb串口号 = new System.Windows.Forms.ComboBox();
            this.comb波特率 = new System.Windows.Forms.ComboBox();
            this.label1 = new System.Windows.Forms.Label();
            this.label2 = new System.Windows.Forms.Label();
            this.label3 = new System.Windows.Forms.Label();
            this.comb设备名称 = new System.Windows.Forms.ComboBox();
            this.comb设备单位 = new System.Windows.Forms.ComboBox();
            this.label4 = new System.Windows.Forms.Label();
            this.label5 = new System.Windows.Forms.Label();
            this.label6 = new System.Windows.Forms.Label();
            this.tb最小值 = new System.Windows.Forms.TextBox();
            this.tb最大值 = new System.Windows.Forms.TextBox();
            this.btn添加 = new System.Windows.Forms.Button();
            this.btn断开 = new System.Windows.Forms.Button();
            this.btn修改设备 = new System.Windows.Forms.Button();
            this.SuspendLayout();
            // 
            // lvData
            // 
            this.lvData.Dock = System.Windows.Forms.DockStyle.Bottom;
            this.lvData.FullRowSelect = true;
            this.lvData.GridLines = true;
            this.lvData.HideSelection = false;
            this.lvData.Location = new System.Drawing.Point(0, 138);
            this.lvData.Name = "lvData";
            this.lvData.Size = new System.Drawing.Size(1147, 374);
            this.lvData.TabIndex = 0;
            this.lvData.UseCompatibleStateImageBehavior = false;
            this.lvData.View = System.Windows.Forms.View.Details;
            // 
            // comb串口号
            // 
            this.comb串口号.DropDownStyle = System.Windows.Forms.ComboBoxStyle.DropDownList;
            this.comb串口号.FormattingEnabled = true;
            this.comb串口号.Location = new System.Drawing.Point(97, 22);
            this.comb串口号.Name = "comb串口号";
            this.comb串口号.Size = new System.Drawing.Size(137, 23);
            this.comb串口号.TabIndex = 1;
            // 
            // comb波特率
            // 
            this.comb波特率.DropDownStyle = System.Windows.Forms.ComboBoxStyle.DropDownList;
            this.comb波特率.FormattingEnabled = true;
            this.comb波特率.Location = new System.Drawing.Point(97, 67);
            this.comb波特率.Name = "comb波特率";
            this.comb波特率.Size = new System.Drawing.Size(137, 23);
            this.comb波特率.TabIndex = 2;
            // 
            // label1
            // 
            this.label1.AutoSize = true;
            this.label1.Location = new System.Drawing.Point(12, 25);
            this.label1.Name = "label1";
            this.label1.Size = new System.Drawing.Size(67, 15);
            this.label1.TabIndex = 3;
            this.label1.Text = "串口号：";
            // 
            // label2
            // 
            this.label2.AutoSize = true;
            this.label2.Location = new System.Drawing.Point(12, 70);
            this.label2.Name = "label2";
            this.label2.Size = new System.Drawing.Size(67, 15);
            this.label2.TabIndex = 4;
            this.label2.Text = "波特率：";
            // 
            // label3
            // 
            this.label3.AutoSize = true;
            this.label3.Location = new System.Drawing.Point(287, 25);
            this.label3.Name = "label3";
            this.label3.Size = new System.Drawing.Size(82, 15);
            this.label3.TabIndex = 5;
            this.label3.Text = "设备名称：";
            // 
            // comb设备名称
            // 
            this.comb设备名称.DropDownStyle = System.Windows.Forms.ComboBoxStyle.DropDownList;
            this.comb设备名称.FormattingEnabled = true;
            this.comb设备名称.Location = new System.Drawing.Point(376, 22);
            this.comb设备名称.Name = "comb设备名称";
            this.comb设备名称.Size = new System.Drawing.Size(257, 23);
            this.comb设备名称.TabIndex = 6;
            this.comb设备名称.SelectedIndexChanged += new System.EventHandler(this.comb设备名称_SelectedIndexChanged);
            // 
            // comb设备单位
            // 
            this.comb设备单位.DropDownStyle = System.Windows.Forms.ComboBoxStyle.DropDownList;
            this.comb设备单位.FormattingEnabled = true;
            this.comb设备单位.Location = new System.Drawing.Point(376, 70);
            this.comb设备单位.Name = "comb设备单位";
            this.comb设备单位.Size = new System.Drawing.Size(257, 23);
            this.comb设备单位.TabIndex = 8;
            // 
            // label4
            // 
            this.label4.AutoSize = true;
            this.label4.Location = new System.Drawing.Point(287, 73);
            this.label4.Name = "label4";
            this.label4.Size = new System.Drawing.Size(82, 15);
            this.label4.TabIndex = 7;
            this.label4.Text = "设备单位：";
            // 
            // label5
            // 
            this.label5.AutoSize = true;
            this.label5.Location = new System.Drawing.Point(669, 25);
            this.label5.Name = "label5";
            this.label5.Size = new System.Drawing.Size(67, 15);
            this.label5.TabIndex = 9;
            this.label5.Text = "最小值：";
            // 
            // label6
            // 
            this.label6.AutoSize = true;
            this.label6.Location = new System.Drawing.Point(669, 78);
            this.label6.Name = "label6";
            this.label6.Size = new System.Drawing.Size(67, 15);
            this.label6.TabIndex = 10;
            this.label6.Text = "最大值：";
            // 
            // tb最小值
            // 
            this.tb最小值.Location = new System.Drawing.Point(762, 25);
            this.tb最小值.Name = "tb最小值";
            this.tb最小值.Size = new System.Drawing.Size(100, 25);
            this.tb最小值.TabIndex = 11;
            // 
            // tb最大值
            // 
            this.tb最大值.Location = new System.Drawing.Point(762, 75);
            this.tb最大值.Name = "tb最大值";
            this.tb最大值.Size = new System.Drawing.Size(100, 25);
            this.tb最大值.TabIndex = 12;
            // 
            // btn添加
            // 
            this.btn添加.Location = new System.Drawing.Point(895, 20);
            this.btn添加.Name = "btn添加";
            this.btn添加.Size = new System.Drawing.Size(75, 37);
            this.btn添加.TabIndex = 13;
            this.btn添加.Text = "添加";
            this.btn添加.UseVisualStyleBackColor = true;
            this.btn添加.Click += new System.EventHandler(this.btn添加_Click);
            // 
            // btn断开
            // 
            this.btn断开.Location = new System.Drawing.Point(895, 70);
            this.btn断开.Name = "btn断开";
            this.btn断开.Size = new System.Drawing.Size(75, 37);
            this.btn断开.TabIndex = 14;
            this.btn断开.Text = "断开";
            this.btn断开.UseVisualStyleBackColor = true;
            this.btn断开.Visible = false;
            // 
            // btn修改设备
            // 
            this.btn修改设备.Location = new System.Drawing.Point(1009, 22);
            this.btn修改设备.Name = "btn修改设备";
            this.btn修改设备.Size = new System.Drawing.Size(75, 37);
            this.btn修改设备.TabIndex = 15;
            this.btn修改设备.Text = "修改设备";
            this.btn修改设备.UseVisualStyleBackColor = true;
            this.btn修改设备.Click += new System.EventHandler(this.btn修改设备_Click);
            // 
            // Form1
            // 
            this.AutoScaleDimensions = new System.Drawing.SizeF(8F, 15F);
            this.AutoScaleMode = System.Windows.Forms.AutoScaleMode.Font;
            this.ClientSize = new System.Drawing.Size(1147, 512);
            this.Controls.Add(this.btn修改设备);
            this.Controls.Add(this.btn断开);
            this.Controls.Add(this.btn添加);
            this.Controls.Add(this.tb最大值);
            this.Controls.Add(this.tb最小值);
            this.Controls.Add(this.label6);
            this.Controls.Add(this.label5);
            this.Controls.Add(this.comb设备单位);
            this.Controls.Add(this.label4);
            this.Controls.Add(this.comb设备名称);
            this.Controls.Add(this.label3);
            this.Controls.Add(this.label2);
            this.Controls.Add(this.label1);
            this.Controls.Add(this.comb波特率);
            this.Controls.Add(this.comb串口号);
            this.Controls.Add(this.lvData);
            this.Name = "Form1";
            this.StartPosition = System.Windows.Forms.FormStartPosition.CenterScreen;
            this.Text = "Form1";
            this.FormClosing += new System.Windows.Forms.FormClosingEventHandler(this.Form1_FormClosing);
            this.Load += new System.EventHandler(this.Form1_Load);
            this.ResumeLayout(false);
            this.PerformLayout();

        }

        #endregion

        private System.Windows.Forms.ListView lvData;
        private System.Windows.Forms.ComboBox comb串口号;
        private System.Windows.Forms.ComboBox comb波特率;
        private System.Windows.Forms.Label label1;
        private System.Windows.Forms.Label label2;
        private System.Windows.Forms.Label label3;
        private System.Windows.Forms.ComboBox comb设备名称;
        private System.Windows.Forms.ComboBox comb设备单位;
        private System.Windows.Forms.Label label4;
        private System.Windows.Forms.Label label5;
        private System.Windows.Forms.Label label6;
        private System.Windows.Forms.TextBox tb最小值;
        private System.Windows.Forms.TextBox tb最大值;
        private System.Windows.Forms.Button btn添加;
        private System.Windows.Forms.Button btn断开;
        private System.Windows.Forms.Button btn修改设备;
    }
}

