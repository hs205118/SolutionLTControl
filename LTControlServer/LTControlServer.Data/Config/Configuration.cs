/*******************************************************************************
* Copyright (C) LTControlServer.Com
* 
* Author: dj.wong
* Create Date: 09/04/2015 11:47:14
* Description: Automated building by service@LTControlServer.com 
* 
* Revision History:
* Date         Author               Description
*
*********************************************************************************/
//测试目录
//#define USE_CATE_MANAGE

using System;
using System.Collections.Generic;
using System.Data.Entity;
using System.Data.Entity.Migrations;
using System.Linq;
using System.Linq.Expressions;
using LTControlServer.Core.Extentions;
using LTControlServer.Data.Config;
using LTControlServer.Entity;

namespace LTControlServer.Data
{
    /// <summary>
    /// 数据库初始化
    /// </summary>
    internal sealed class Configuration : DbMigrationsConfiguration<LTControlServerContext>
    {
        private readonly DateTime now = new DateTime(2019, 7, 23, 23, 22, 21);

        public Configuration()
        {
            AutomaticMigrationsEnabled = true;//启用自动迁移
            AutomaticMigrationDataLossAllowed = true;//是否允许接受数据丢失的情况，false=不允许，会抛异常；true=允许，有可能数据会丢失
        }

        protected override void Seed(LTControlServerContext context)
        {
            {
                DbSet<UserEntity> set = context.Set<UserEntity>();
                int nCount = set.Count();
                if(nCount > 0)
                {
                    return;
                }
            }

            //超级管理员授权/游客授权
            List<RoleMenuEntity> rolesMenus = new List<RoleMenuEntity>();

#region 用户
            var admin = new UserEntity
            {
                LoginName = "admin",
                RealName = "超级管理员",
                Password = "123456".ToMD5(),
                Email = "admin@LTControlServer.com",
                Status = 2,
                CreateDateTime = now
            };

            //用户
            var user = new List<UserEntity>
            {
                admin
            };
#endregion

#region 菜单
            //用于标记每一个菜单的顺序。
            //一级菜单通过“++nLevel1Order”让一级菜单是 1，2，3，4排序
            //二级菜单通过 （100*nLevel1Order + N）的方式排序
            //三级菜单1，2，3，4的方式排序
            int nLevel1Order = 0;
            //保存一级菜单当前的id
            //如“系统设置”为1，
            //到了“订单管理”，则是“系统设置”+“所有的菜单数量nMenuCount”
            int nTempParentId = 1;
            //菜单数量（一级菜单+二级菜单+三级菜单）
            int nMenuCount = 0;
            var menus = new List<MenuEntity> { };

            #region 系统设置
            {
                //nTempParentId初始化为1
                nTempParentId = nMenuCount + 1;

                #region 第一级
                var system = new MenuEntity
                {
                    Name = "系统设置",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(system);
                //加了一个菜单了
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                #endregion

                #region 第二级
                {
                    #region 菜单管理
                    {
                        #region 暂时屏蔽菜单管理，后面菜单通过程序初始化的时候默认添加
                        #if USE_MENU_MANAGER
                                    var menuMgr = new MenuEntity
                                    {
                                        ParentId = nTempParentId,
                                        Name = "菜单管理",
                                        Url = "/Adm/Menu/Index",
                                        Type = 2,
                                        CreateDateTime = now,
                                        Order = nLevel1Order*100 + 1
                                    };
                                    menus.Add(menuMgr);
                                    nMenuCount++;

                                    //获取子按钮（每次新增添加、修改、删除三个按钮）
                                    var menuBtns = GetMenuButtons(nMenuCount, "Menu");
                                    menus.AddRange(menuBtns);
                                    nMenuCount += 3;
                        #endif
                        #endregion
                    }
                    #endregion

                    #region 角色管理
                    {
                        #region 屏蔽角色管理，因为角色内置到数据库中
#if USE_ROLE_MANAGE
            //id=3
            var roleMgr = new MenuEntity
            {
                ParentId = nTempParentId,
                Name = "角色管理",
                Url = "/Adm/Role/Index",
                Type = 2,
                CreateDateTime = now,
                Order = nLevel1Order * 100 + 2
            };
            nMenuCount++;
            menus.Add(roleMgr);

            var rolwBtns = GetMenuButtons(nMenuCount, "Role");
            menus.AddRange(rolwBtns);
            nMenuCount += 3;
#endif
                        #endregion

                    }
                    #endregion

                    #region 角色授权
                    {
                        #region 屏蔽角色授权，因为内置到数据库中
#if USE_ROLE_SET_POWER
            //id = 5
            var roleAuthMgr = new MenuEntity
            {
                ParentId = nTempParentId,
                Name = "角色授权",
                Url = "/Adm/Role/AuthMenus",
                Type = 2,
                CreateDateTime = now,
                Order = nLevel1Order * 100 + 4
            };
            menus.Add(roleAuthMgr);
            nMenuCount++;
#endif
                        #endregion
                    }
                    #endregion

                    #region 用户管理
                    {
                        //id=4
                        var userMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "用户管理",
                            Url = "/Adm/User/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 3
                        };
                        nMenuCount++;
                        menus.Add(userMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                        var userBtns = GetMenuButtons(nMenuCount, "User");
                        userBtns.Add(new MenuEntity
                        {
                            ParentId = nMenuCount,
                            Name = "用户角色授权",
                            Url = string.Format("/Adm/{0}/Authen", "User"),
                            Type = 3,
                            CreateDateTime = now,
                            Order = 4
                        });
                        menus.AddRange(userBtns);
                        nMenuCount += userBtns.Count;
                    }
                    #endregion
                }
                #endregion
            }
            #endregion

            #region 软件授权
            {
                nTempParentId = nMenuCount + 1;

                #region 第一级
                var system = new MenuEntity
                {
                    Name = "软件授权",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(system);
                //加了一个菜单了
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                #endregion

                #region 第二级
                {
                    #region 授权账号
                    {
                        //id=4
                        var userMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "授权账号",
                            Url = "/Adm/Client/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 1
                        };
                        nMenuCount++;
                        menus.Add(userMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                        #region 第三级
                        {
                            //软件授权： 添加(不要添加)，修改，删除
                            var clientBtns = GetMenuButtons(nMenuCount, "Client", false);
                            menus.AddRange(clientBtns);
                            nMenuCount += clientBtns.Count;
                        }
                        #endregion
                    }
                    #endregion

                    #region 订单记录
                    {
                        //id=4
                        var userMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "订单记录",
                            Url = "/Adm/ClientOrder/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 2
                        };
                        nMenuCount++;
                        menus.Add(userMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                    }

                    #endregion

                    #region 收款设置
                    {
                        //id=4
                        var userMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "收款设置",
                            Url = "/Adm/ClientOrderType/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 3
                        };
                        nMenuCount++;
                        menus.Add(userMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                        #region 第三级
                        {
                            //软件授权： 添加(不要添加)，修改，删除
                            var clientBtns = GetMenuButtons(nMenuCount, "ClientOrderType");
                            menus.AddRange(clientBtns);
                            nMenuCount += clientBtns.Count;
                        }
                        #endregion
                    }

                    #endregion

                    #region 收款账户
                    {
                        //id=4
                        var userMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "收款账户",
                            Url = "/Adm/Client/WechatConfig",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 4
                        };
                        nMenuCount++;
                        menus.Add(userMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                    }

                    #endregion
                }
                #endregion
            }
            #endregion

            #region 目录配置
            {
#if USE_CATE_MANAGE
            nTempParentId = nMenuCount + 1;
            var cateMgr = new MenuEntity
            {
                Name = "目录管理",
                Url = "#",
                Type = 1,
                CreateDateTime = now,
                Order = ++nLevel1Order
            };
            menus.Add(cateMgr);
            nMenuCount++;

            var cateDetail = new MenuEntity
            {
                ParentId = nTempParentId,
                Name = "目录列表",
                Url = "/Adm/Cate/Index",
                Type = 2,
                CreateDateTime = now,
                Order = nLevel1Order * 100 + 1
            };
            nMenuCount++;
            menus.Add(cateDetail);

            var cateBtns = GetMenuButtons(nMenuCount, "Cate");
            menus.AddRange(cateBtns);
            nMenuCount += 3;
#endif
            }
            #endregion

            #region 图片管理
            {
                //id = 6
                nTempParentId = nMenuCount + 1;
                var resource = new MenuEntity
                {
                    Name = "照片管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(resource);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //id=7
                var fileMgr = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "文件管理",
                    Url = "/Adm/File/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                nMenuCount++;
                menus.Add(fileMgr);
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //文件管理的子菜单按钮
                var fileBtns = new List<MenuEntity>
            {
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "上传",
                    Url = string.Format("/Adm/{0}/Add", "File"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 1
                },
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "删除",
                    Url = string.Format("/Adm/{0}/Delete", "File"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 2
                },
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "管理员显示用户列表",
                    Url = "",
                    Type = 3,
                    CreateDateTime = now,
                    Order = 3
                }
            };
                menus.AddRange(fileBtns);
                nMenuCount += 3;

                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount - 2 });//上传
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount - 1 });//删除
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });//管理员查看其他用户文件
                                                                                       //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount - 2 });//上传
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount - 1 });//删除
            }
            #endregion

            #region 订单管理
            {


                //id = 8
                nTempParentId = nMenuCount + 1;
                var orderMenu = new MenuEntity
                {
                    Name = "订单管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(orderMenu);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //id=9
                var orderDetail = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "订单列表",
                    Url = "/Adm/Order/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                nMenuCount++;
                menus.Add(orderDetail);

                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //订单列表的子菜单按钮
                var orderDetailBtns = new List<MenuEntity>
            {
#if ORDER_SUPPORT_DELETE
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "删除",
                    Url = string.Format("/Adm/{0}/Delete", "Order"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 1
                },
#endif
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "管理员显示用户列表",
                    Url = "",// string.Format("/Adm/{0}/Delete", "Order"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 2
                }
            };
                menus.AddRange(orderDetailBtns);
#if ORDER_SUPPORT_DELETE
            nMenuCount += 2;
#else
                nMenuCount += 1;
#endif
                //一般管理员
#if ORDER_SUPPORT_DELETE
            rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount - 1 });
#endif
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

#if ORDER_SUPPORT_DELETE
            //普通用户
            rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount - 1 });
#endif

                //id=10

                var orderStatic = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "订单统计",
                    Url = "/Adm/OrderStatistics/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 2
                };
                menus.Add(orderStatic);
                nMenuCount++;

                //订单列表的子菜单按钮
                var orderStatisticsBtns = new List<MenuEntity>
            {
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "管理员显示用户列表",
                    Url = "",// string.Format("/Adm/{0}/Delete", "Order"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 1
                }
            };
                menus.AddRange(orderStatisticsBtns);
                nMenuCount += 1;


#if USE_ORDER_STATIC
            var orderRecord = new MenuEntity
            {
                ParentId = nTempParentId,
                Name = "费用记录",
                Url = "/Adm/Order/Record",
                Type = 2,
                CreateDateTime = now,
                Order = nLevel1Order * 100 + 3
            };
            menus.Add(orderRecord);
            nMenuCount++;
#endif
            }
            #endregion

            #region 价格管理
            {
                //id = 11
                nTempParentId = nMenuCount + 1;
                var priceMenu = new MenuEntity
                {
                    Name = "价格管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(priceMenu);
                nMenuCount++;

                //id=12
                var priceType = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "商品类型",
                    Url = "/Adm/GoodsType/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(priceType);
                nMenuCount++;

                var priceBtns = GetMenuButtons(nMenuCount, "GoodsType");
                menus.AddRange(priceBtns);
                nMenuCount += 3;

                //id=13
                var priceSetting = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "价格设置",
                    Url = "/Adm/GoodsPrice/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 2
                };
                menus.Add(priceSetting);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                var priceSettingBtns = new List<MenuEntity>
            {
                new MenuEntity
                {
                    ParentId = nMenuCount,
                    Name = "价格设置",
                    Url = string.Format("/Adm/{0}/Edit", "GoodsPrice"),
                    Type = 3,
                    CreateDateTime = now,
                    Order = 1
                }
            };
                menus.AddRange(priceSettingBtns);
                nMenuCount += 1;
            }
            #endregion

            #region 配置管理
            {
                //id = 11
                nTempParentId = nMenuCount + 1;
                var cfgMenu = new MenuEntity
                {
                    Name = "支付配置",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(cfgMenu);
                nMenuCount++;

                //id=12
                var cfgDefault = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "默认账户",
                    Url = "/Adm/WebchatConfig/Default",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(cfgDefault);
                nMenuCount++;

                //id=13
                var cfgNormal = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "个人账号",
                    Url = "/Adm/WebchatConfig/NormalIndex",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 2
                };
                menus.Add(cfgNormal);
                nMenuCount++;

                var webchatConfigBtns = GetMenuButtons(nMenuCount, "WebchatConfig");
                menus.AddRange(webchatConfigBtns);
                nMenuCount += 3;
            }
            #endregion

            #region 统计管理
            /*
            {
                nTempParentId = nMenuCount + 1;
                var menuLevel1 = new MenuEntity
                {
                    Name = "统计管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(menuLevel1);
                nMenuCount++;

                {
                    var menuLevel2 = new MenuEntity
                    {
                        ParentId = nTempParentId,
                        Name = "统计类型",
                        Url = "/Adm/StatisticsType/Index",
                        Type = 2,
                        CreateDateTime = now,
                        Order = nLevel1Order * 100 + 1
                    };
                    menus.Add(menuLevel2);
                    nMenuCount++;

                    {
                        var menuLevel3 = GetMenuButtons(nMenuCount, "StatisticsType");
                        menus.AddRange(priceBtns);
                        nMenuCount += 3;
                    }
                }
                {
                    var menuLevel2 = new MenuEntity
                    {
                        ParentId = nTempParentId,
                        Name = "统计记录",
                        Url = "/Adm/StatisticsRecord/Index",
                        Type = 2,
                        CreateDateTime = now,
                        Order = nLevel1Order * 100 + 1
                    };
                    menus.Add(menuLevel2);
                    nMenuCount++;
                }
            }
            */
            #endregion

            #region 日志查看
            {


                //id=14
                nTempParentId = nMenuCount + 1;
                var log = new MenuEntity
                {
                    Name = "日志查看",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(log);
                nMenuCount++;

                //id=15
                var logLogin = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "登录日志",
                    Url = "/Adm/Loginlog/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(logLogin);
                nMenuCount++;

                //id=16
                var logRecord = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "访问日志",
                    Url = "/Adm/PageView/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 2
                };
                menus.Add(logRecord);
                nMenuCount++;
            }
            #endregion

            #region 密码管理
            {


                nTempParentId = nMenuCount + 1;
                var pwd = new MenuEntity
                {
                    Name = "密码管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(pwd);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //id=15
                var pwdChange = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "修改密码",
                    Url = "/Adm/User/ChangePwd",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(pwdChange);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });
            }
            #endregion

            #region 通知管理
            {
                //id = 11
                nTempParentId = nMenuCount + 1;
                var noticMenu = new MenuEntity
                {
                    Name = "通知管理",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(noticMenu);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //id=12
                var noticDefault = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "通知配置",
                    Url = "/Adm/NoticeConfig/Default",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(noticDefault);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                //普通用户
                rolesMenus.Add(new RoleMenuEntity { RoleId = 3, MenuId = nMenuCount });

                //id=13
                var noticNormal = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "通知列表",
                    Url = "/Adm/NoticeConfig/NormalIndex",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 2
                };
                menus.Add(noticNormal);
                nMenuCount++;

                var noticConfigBtns = GetMenuButtons(nMenuCount, "NoticeConfig");
                menus.AddRange(noticConfigBtns);
                nMenuCount += 3;
            }
            #endregion

            #region 打印记录
            {
                //id = 11
                nTempParentId = nMenuCount + 1;
                var noticMenu = new MenuEntity
                {
                    Name = "打印记录",
                    Url = "#",
                    Type = 1,
                    CreateDateTime = now,
                    Order = ++nLevel1Order
                };
                menus.Add(noticMenu);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                //id=12
                var noticDefault = new MenuEntity
                {
                    ParentId = nTempParentId,
                    Name = "打印记录",
                    Url = "/Adm/PrintRecord/Index",
                    Type = 2,
                    CreateDateTime = now,
                    Order = nLevel1Order * 100 + 1
                };
                menus.Add(noticDefault);
                nMenuCount++;
                //一般管理员
                rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
               
            }
            #endregion

            #endregion

            #region 角色

            var superAdminRole = new RoleEntity { Name = "超级管理员", Description = "拥有系统所有权限！"};
            var adminRole = new RoleEntity { Name = "普通管理员", Description = "拥有系统所有查看权限！" };
            var normalRole = new RoleEntity { Name = "普通用户", Description = "只具备基本权限！" };
            var 大照片关注公众号Role = new RoleEntity { Name = "大照片关注公众号", Description = "大照片关注公众号" };
            var 小照片关注公众号Role = new RoleEntity { Name = "小照片关注公众号", Description = "小照片关注公众号" };

            List<RoleEntity> roles = new List<RoleEntity>
            {
                superAdminRole,adminRole,normalRole
            };

#endregion

#region 用户角色关系

            List<UserRoleEntity> userRoles = new List<UserRoleEntity>
            {
                new UserRoleEntity { UserId = 1, RoleId = 1}
            };

#endregion

#region 角色菜单权限关系
            var len = menus.Count;
            for (int i = 0; i < len; i++)
            {
                //超级管理员，设置所有权限
                rolesMenus.Add(new RoleMenuEntity {RoleId = 1, MenuId = i + 1});
            }
            #endregion



            #region APP
            {
                List<AppEntity> liApp = new List<AppEntity>()
                {
                    new AppEntity()
                    {
                        ClientAppId = "AUTO_PRINTER_APP_ID",
                        Name = "自动打印"
                    }
                };
                AddOrUpdate(context, m => m.ClientAppId, liApp.ToArray());
            }
            #endregion



            #region 授权端初始化
            {
            }
            #endregion

#if DEBUG
            {

            }
#endif

            AddOrUpdate(context, m => m.LoginName, user.ToArray());

            AddOrUpdate(context, m => new { m.ParentId, m.Name, m.Type }, menus.ToArray());

            AddOrUpdate(context, m => m.Name, roles.ToArray());

            AddOrUpdate(context, m => new { m.UserId, m.RoleId }, userRoles.ToArray());

            AddOrUpdate(context, m => new { m.MenuId, m.RoleId }, rolesMenus.ToArray());

            
        
        }

#region Private

        /// <summary>
        /// 获取菜单的基础按钮
        /// </summary>
        /// <param name="parentId"></param>
        /// <param name="controllerName"></param>
        /// <returns></returns>
        List<MenuEntity> GetMenuButtons(int parentId, string controllerName
            ,bool bAdd = true
            ,string strFunctionOthers = "")
        {
            List < MenuEntity > liRet = new List<MenuEntity>();
            #region 添加
            {
                if (bAdd)
                {
                    liRet.Add(new MenuEntity
                    {
                        ParentId = parentId,
                        Name = "添加",
                        Url = string.Format("/Adm/{0}/Add" + strFunctionOthers, controllerName),
                        Type = 3,
                        CreateDateTime = now,
                        Order = liRet.Count + 1
                    });
                }
            }
            #endregion

            #region 修改
            liRet.Add(new MenuEntity
            {
                ParentId = parentId,
                Name = "修改",
                Url = string.Format("/Adm/{0}/Edit" + strFunctionOthers, controllerName),
                Type = 3,
                CreateDateTime = now,
                Order = liRet.Count + 1
            });
            #endregion

            #region 删除
            liRet.Add(new MenuEntity
            {
                ParentId = parentId,
                Name = "删除",
                Url = string.Format("/Adm/{0}/Delete" + strFunctionOthers, controllerName),
                Type = 3,
                CreateDateTime = now,
                Order = liRet.Count + 1
            });
            #endregion

            return liRet;
        }

        /// <summary>
        /// 添加更新数据
        /// </summary>
        /// <typeparam name="T"></typeparam>
        /// <param name="context"></param>
        /// <param name="exp"></param>
        /// <param name="param"></param>
        void AddOrUpdate<T>(DbContext context, Expression<Func<T, object>> exp, T[] param) where T : class
        {
            DbSet<T> set = context.Set<T>();
            set.AddOrUpdate(exp, param);
        }
        #endregion
    }
}
