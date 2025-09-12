/*******************************************************************************
* Copyright (C) LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 2015/8/21
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
*
*********************************************************************************/
using System;
using System.Web.Optimization;

namespace LTControlServer.Web
{
    public class BundleConfig
    {
        // 有关 Bundling 的详细信息，请访问 http://go.microsoft.com/fwlink/?LinkId=254725
        public static void RegisterBundles(BundleCollection bundles)
        {
            //重新处理bundle忽略资源的规则
            bundles.IgnoreList.Clear();
            AddDefaultIgnorePatterns(bundles.IgnoreList);

            #region JS
            
            //控制面板通用js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/BaseScripts").Include(
                "~/Template/Admin/LTControlServer/js/jquery-1.10.2.min.js",
                "~/Template/Admin/LTControlServer/js/jquery-migrate.js",
                "~/Template/Admin/LTControlServer/js/bootstrap.min.js",
                "~/Template/Admin/LTControlServer/js/modernizr.min.js",
                "~/Template/Admin/LTControlServer/js/jquery.nicescroll.js",
                "~/Template/Admin/LTControlServer/js/slidebars.min.js",
                "~/Template/Admin/LTControlServer/js/switchery/switchery.min.js",
                "~/Template/Admin/LTControlServer/js/switchery/switchery-init.js",
                "~/Template/Admin/LTControlServer/js/sparkline/jquery.sparkline.js",
                "~/Template/Admin/LTControlServer/js/sparkline/sparkline-init.js",
                "~/Template/Admin/LTControlServer/js/jquery.validate.min.js",
                "~/Template/Admin/LTControlServer/js/json2.js",
                "~/Template/Admin/LTControlServer/js/scripts.js"));

            bundles.Add(new LTControlServerScriptBundle("~/Template/Admin/LTControlServer/JS/Layer/BaseLayer").Include(
                "~/Template/Admin/LTControlServer/js/layer/layer.js"));

            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/LTControlServer").Include(
                "~/Template/Admin/LTControlServer/js/LTControlServer.js"));

            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/LTControlServerMenu").Include(
                "~/Template/Admin/LTControlServer/js/LTControlServer.menu.js"));

            

            //DataTable
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/DataTable").Include(
                "~/Template/Admin/LTControlServer/js/data-table/js/jquery.dataTables.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.tableTools.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/bootstrap-dataTable.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.colVis.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.responsive.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.scroller.min.js",
                "~/Template/Admin/LTControlServer/js/LTControlServer.tables.js"));

            //DataTable Demo Page
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/DataTableDemo").Include(
                "~/Template/Admin/LTControlServer/js/data-table/js/jquery.dataTables.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.tableTools.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/bootstrap-dataTable.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.colVis.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.responsive.min.js",
                "~/Template/Admin/LTControlServer/js/data-table/js/dataTables.scroller.min.js",
                "~/Template/Admin/LTControlServer/js/data-table-init.js"));

            //tree
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Tree").Include(
                "~/Template/Admin/LTControlServer/js/fuelux/js/tree.min.js"));

            //login page
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Login").Include(
                "~/Template/Admin/LTControlServer/js/jquery-1.10.2.min.js",
                "~/Template/Admin/LTControlServer/js/bootstrap.min.js", 
                "~/Template/Admin/LTControlServer/js/jquery.validate.min.js",
                "~/Template/Admin/LTControlServer/js/LTControlServer.login.valid.js"));

            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/OrderStatistics").Include(
                "~/Template/Admin/LTControlServer/js/jquery-1.10.2.min.js",
                "~/Template/Admin/LTControlServer/js/date/WdatePicker.js",
                "~/Template/Admin/LTControlServer/js/highcharts.js"));

            //select2 js
            bundles.Add(new ScriptBundle("~/JS/Admin/LTControlServer/Select").Include(
                "~/Template/Admin/LTControlServer/js/select2.js",
                "~/Template/Admin/LTControlServer/js/select2-init.js"));

            //nesttable js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Nestable").Include(
                "~/Template/Admin/LTControlServer/js/nestable/jquery.nestable.js"));

            //tagsinput js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Tags").Include(
                "~/Template/Admin/LTControlServer/js/tags-input.js",
                "~/Template/Admin/LTControlServer/js/tags-input-init.js"));

            //fileinput js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/File").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-fileinput-master/js/fileinput.js",
                "~/Template/Admin/LTControlServer/js/file-input-init.js"));

            //email js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Email").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/wysihtml5-0.3.0.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/bootstrap-wysihtml5.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-fileinput-master/js/fileinput.js",
                "~/Template/Admin/LTControlServer/js/file-input-init.js"));

            //editor js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/Editor").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/wysihtml5-0.3.0.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/bootstrap-wysihtml5.js",
                "~/Template/Admin/LTControlServer/js/summernote/dist/summernote.min.js"));

            //icheck js
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/FormValidate").Include(
                "~/Template/Admin/LTControlServer/js/jquery.validate.min.js",
                "~/Template/Admin/LTControlServer/js/form-validation-init.js",
                "~/Template/Admin/LTControlServer/js/icheck/skins/icheck.min.js"));

            //Advance demo js
            bundles.Add(new ScriptBundle("~/JS/Admin/LTControlServer/Advance").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-datepicker/js/bootstrap-datepicker.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-datetimepicker/js/bootstrap-datetimepicker.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-daterangepicker/moment.min.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-daterangepicker/daterangepicker.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-colorpicker/js/bootstrap-colorpicker.js",
                "~/Template/Admin/LTControlServer/js/bootstrap-timepicker/js/bootstrap-timepicker.js",
                "~/Template/Admin/LTControlServer/js/picker-init.js",
                "~/Template/Admin/LTControlServer/js/icheck/skins/icheck.min.js",
                "~/Template/Admin/LTControlServer/js/icheck-init.js",
                "~/Template/Admin/LTControlServer/js/tags-input.js",
                "~/Template/Admin/LTControlServer/js/tags-input-init.js",
                "~/Template/Admin/LTControlServer/js/touchspin.js",
                "~/Template/Admin/LTControlServer/js/spinner-init.js",
                "~/Template/Admin/LTControlServer/js/dropzone.js",
                "~/Template/Admin/LTControlServer/js/select2.js",
                "~/Template/Admin/LTControlServer/js/select2-init.js"));

            //flot chart demo
            bundles.Add(new ScriptBundle("~/JS/Admin/LTControlServer/Chart").Include(
                "~/Template/admin/LTControlServer/js/sparkline/jquery.sparkline.js",
                "~/Template/Admin/LTControlServer/js/sparkline/sparkline-init.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.resize.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.tooltip.min.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.pie.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.selection.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.selection.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.stack.js",
                "~/Template/Admin/LTControlServer/js/flot-chart/jquery.flot.crosshair.js",
                "~/Template/Admin/LTControlServer/js/flot-chart-init.js"));

            //morris chart demo
            bundles.Add(new ScriptBundle("~/JS/Admin/LTControlServer/ChartMorris").Include(
                "~/Template/admin/LTControlServer/js/morris-chart/morris.js",
                "~/Template/Admin/LTControlServer/js/morris-chart/raphael-min.js",
                "~/Template/Admin/LTControlServer/js/morris-init.js"));

            //chartjs demo
            bundles.Add(new ScriptBundle("~/JS/Admin/LTControlServer/ChartJs").Include(
                "~/Template/admin/LTControlServer/js/chart-js/chart.js",
                "~/Template/Admin/LTControlServer/js/chartJs-init.js"));

            bundles.Add(new LTControlServerScriptBundle("~/JS/Front/Web/Home").Include(
                "~/Template/front/web/js/jquery.js",
                "~/Template/front/web/js/bootstrap.min.js",
                "~/Template/front/web/js/jquery.prettyPhoto.js",
                "~/Template/front/web/js/jquery.isotope.min.js",
                "~/Template/front/web/js/main.js",
                "~/Template/front/web/js/wow.min.js"
                ));

            //File管理
            bundles.Add(new LTControlServerScriptBundle("~/JS/Admin/LTControlServer/File").Include(
                "~/Template/front/web/js/jquery.js",
                "~/Template/Admin/LTControlServer/js/webuploader-0.1.5/webuploader.js"
                ));

            #endregion

            #region CSS

            //Base Styles
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/BaseStyles").Include(
                "~/Template/Admin/LTControlServer/css/style.css",
                "~/Template/Admin/LTControlServer/css/style-responsive.css"));

            //Data Table
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/DataTable").Include(
                "~/Template/Admin/LTControlServer/js/data-table/css/jquery.dataTables.css",
                "~/Template/Admin/LTControlServer/js/data-table/css/dataTables.tableTools.css",
                "~/Template/Admin/LTControlServer/js/data-table/css/dataTables.colVis.min.css",
                "~/Template/Admin/LTControlServer/js/data-table/css/dataTables.responsive.css",
                "~/Template/Admin/LTControlServer/js/data-table/css/dataTables.scroller.css"));

            //tree
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/TreeStyle").Include(
                "~/Template/Admin/LTControlServer/js/fuelux/css/tree-style.css"));

            //select2
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/SelectStyle").Include(
                "~/Template/Admin/LTControlServer/css/select2.css",
                "~/Template/Admin/LTControlServer/css/select2-bootstrap.css"));

            //Nestable
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/Nestable").Include(
                "~/Template/Admin/LTControlServer/js/nestable/jquery.nestable.css"));
            //Tagsinput
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/Tags").Include(
                "~/Template/Admin/LTControlServer/css/tagsinput.css"));

            //FileInput
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/File").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-fileinput-master/css/fileinput.css"));

            //Email
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/Email").Include(
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/bootstrap-wysihtml5.css",
                "~/Template/Admin/LTControlServer/js/bootstrap-fileinput-master/css/fileinput.css"));

            //Editor
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/Editor").Include(
                "~/Template/Admin/LTControlServer/js/summernote/dist/summernote.css",
                "~/Template/Admin/LTControlServer/js/bootstrap-wysihtml5/bootstrap-wysihtml5.css"));

            //icheck Demo
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/FormValidate").Include(
                "~/Template/admin/LTControlServer/js/icheck/skins/all.css"));

            //morris chart Demo
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/ChartMorris").Include(
                "~/Template/admin/LTControlServer/js/morris-chart/morris.css"));

            //Advance Demo
            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/Advance").Include(
                "~/Template/admin/LTControlServer/js/icheck/skins/all.css",
                "~/Template/admin/LTControlServer/css/tagsinput.css",
                //"~/Template/admin/LTControlServer/css/dropzone.css",
                "~/Template/admin/LTControlServer/css/select2.css",
                "~/Template/admin/LTControlServer/css/select2-bootstrap.css",
                "~/Template/admin/LTControlServer/css/bootstrap-touchspin.css",
                "~/Template/admin/LTControlServer/js/bootstrap-datepicker/css/datepicker.css",
                "~/Template/admin/LTControlServer/js/bootstrap-timepicker/compiled/timepicker.css",
                "~/Template/admin/LTControlServer/js/bootstrap-colorpicker/css/colorpicker.css",
                "~/Template/admin/LTControlServer/js/bootstrap-daterangepicker/daterangepicker-bs3.css",
                "~/Template/admin/LTControlServer/js/bootstrap-datetimepicker/css/datetimepicker.css"));

            bundles.Add(new StyleBundle("~/JS/Admin/LTControlServer/OrderStatisticsCSS").Include(
                "~/Template/Admin/LTControlServer/js/date/skin/WdatePicker.css"));

            //front web/index
            bundles.Add(new StyleBundle("~/css/front/web/home").Include(
                "~/Template/front/web/css/bootstrap.min.css",
                "~/Template/front/web/css/font-awesome.min.css",
                "~/Template/front/web/css/animate.min.css",
                "~/Template/front/web/css/prettyPhoto.css",
                "~/Template/front/web/css/main.css",
                "~/Template/front/web/css/responsive.css"));

            bundles.Add(new StyleBundle("~/Template/Admin/LTControlServer/Css/File").Include(
                "~/Template/Admin/LTControlServer/js/webuploader-0.1.5/webuploader.css",
                "~/Template/Admin/LTControlServer/js/webuploader-0.1.5/style.css",
                "~/Template/Admin/LTControlServer/js/webuploader-0.1.5/demo.css"
                ));

            #endregion

            //BundleTable.EnableOptimizations = true;//强制启用压缩
        }
        /// <summary>
        /// 添加bundle需要忽略的表达式的资源
        /// </summary>
        /// <param name="ignoreList"></param>
        public static void AddDefaultIgnorePatterns(IgnoreList ignoreList)
        {
            if (ignoreList == null)
                throw new ArgumentNullException(nameof(ignoreList));

            ignoreList.Ignore("*.intellisense.js");
            ignoreList.Ignore("*-vsdoc.js");
            ignoreList.Ignore("*.debug.js", OptimizationMode.WhenEnabled);
            //ignoreList.Ignore("*.min.js", OptimizationMode.WhenDisabled);
            //ignoreList.Ignore("*.min.css", OptimizationMode.WhenDisabled);
        }
    }
}