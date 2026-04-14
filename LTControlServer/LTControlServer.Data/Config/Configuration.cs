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
            // 修改时间：2026-03-31  修改原因：增量添加错误日志管理菜单，已部署环境动态补充，幂等安全
            SeedErrorLogMenu(context);
            // 修改时间：2026-04-14  修改原因：增量添加隐私政策管理、用户数据菜单及权限
            SeedPrivacyConfigMenu(context);
            SeedUserDataMenu(context);
            SeedPrivacyPolicyVersion(context);

            {
                DbSet<UserEntity> set = context.Set<UserEntity>();
                int nCount = set.Count();
                if(nCount > 0)
                {
                    return;
                }
            }

            List<RoleMenuEntity> rolesMenus = new List<RoleMenuEntity>();
            var menus = new List<MenuEntity> { };

            #region 菜单
            {
                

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
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    #endregion

                    #region 第二级
                    {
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
                            rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });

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

                #region 配置管理
                {
                    //id = 6
                    nTempParentId = nMenuCount + 1;
                    var resource = new MenuEntity
                    {
                        Name = "配置管理",
                        Url = "#",
                        Type = 1,
                        CreateDateTime = now,
                        Order = ++nLevel1Order
                    };
                    menus.Add(resource);
                    nMenuCount++;
                    //一般管理员
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });

                    #region 多语言
                    {
                        var fileMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "语言管理",
                            Url = "/Adm/Language/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 1
                        };
                        nMenuCount++;
                        menus.Add(fileMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });

                        //文件管理的子菜单按钮
                        var fileBtns = new List<MenuEntity>
                        {
                            new MenuEntity
                            {
                                ParentId = nMenuCount,
                                Name = "上传",
                                Url = string.Format("/Adm/{0}/Add", "Language"),
                                Type = 3,
                                CreateDateTime = now,
                                Order = 1
                            },
                            new MenuEntity
                            {
                                ParentId = nMenuCount,
                                Name = "删除",
                                Url = string.Format("/Adm/{0}/Delete", "Language"),
                                Type = 3,
                                CreateDateTime = now,
                                Order = 2
                            }
                        };
                        menus.AddRange(fileBtns);
                        nMenuCount += fileBtns.Count;

                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount - 1 });//上传
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });//删除
                    }
                    #endregion

                    #region 配置
                    {
                        var fileMgr = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "配置管理",
                            Url = "/Adm/SettingConfig/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 1
                        };
                        nMenuCount++;
                        menus.Add(fileMgr);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });

                        //文件管理的子菜单按钮
                        var fileBtns = new List<MenuEntity>
                        {
                            new MenuEntity
                            {
                                ParentId = nMenuCount,
                                Name = "上传",
                                Url = string.Format("/Adm/{0}/Add", "SettingConfig"),
                                Type = 3,
                                CreateDateTime = now,
                                Order = 1
                            },
                            new MenuEntity
                            {
                                ParentId = nMenuCount,
                                Name = "删除",
                                Url = string.Format("/Adm/{0}/Delete", "Language"),
                                Type = 3,
                                CreateDateTime = now,
                                Order = 2
                            }
                        };
                        menus.AddRange(fileBtns);
                        nMenuCount += fileBtns.Count;

                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount - 1 });//上传
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });//删除
                    }
                    #endregion

                    // 修改时间：2026-04-15  修改原因：将"隐私升级"放入配置管理模块下
                    #region 隐私升级
                    {
                        var privacyUpgrade = new MenuEntity
                        {
                            ParentId = nTempParentId,
                            Name = "隐私升级",
                            Url = "/Adm/PrivacyConfig/Index",
                            Type = 2,
                            CreateDateTime = now,
                            Order = nLevel1Order * 100 + 2
                        };
                        nMenuCount++;
                        menus.Add(privacyUpgrade);
                        //一般管理员
                        rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    }
                    #endregion
                }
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
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    //普通用户
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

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
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    //普通用户
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                }
                #endregion

                // 修改时间：2026-04-15  修改原因：移除独立的"隐私政策管理"模块，将"隐私升级"放入上方"配置管理"模块下

                #region 用户数据
                {
                    nTempParentId = nMenuCount + 1;
                    var userDataModule = new MenuEntity
                    {
                        Name = "用户数据",
                        Url = "#",
                        Type = 1,
                        CreateDateTime = now,
                        Order = ++nLevel1Order
                    };
                    menus.Add(userDataModule);
                    nMenuCount++;
                    //一般管理员
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    //普通用户
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                    var collectionRecords = new MenuEntity
                    {
                        ParentId = nTempParentId,
                        Name = "采集记录",
                        Url = "/Adm/UserData/CollectionRecords",
                        Type = 2,
                        CreateDateTime = now,
                        Order = nLevel1Order * 100 + 1
                    };
                    menus.Add(collectionRecords);
                    nMenuCount++;
                    //一般管理员
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    //普通用户
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });

                    var inspectionRecords = new MenuEntity
                    {
                        ParentId = nTempParentId,
                        Name = "巡检记录",
                        Url = "/Adm/UserData/InspectionRecords",
                        Type = 2,
                        CreateDateTime = now,
                        Order = nLevel1Order * 100 + 2
                    };
                    menus.Add(inspectionRecords);
                    nMenuCount++;
                    //一般管理员
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 1, MenuId = nMenuCount });
                    //普通用户
                    rolesMenus.Add(new RoleMenuEntity { RoleId = 2, MenuId = nMenuCount });
                }
                #endregion

            }
            #endregion




            #endregion

            #region 角色

            var superAdminRole = new RoleEntity { Name = "超级管理员", Description = "拥有系统所有权限！"};
            var normalRole = new RoleEntity { Name = "普通用户", Description = "只具备基本权限！" };
           
            List<RoleEntity> roles = new List<RoleEntity>
            {
                superAdminRole,normalRole
            };

#endregion

#region 用户角色关系

            List<UserRoleEntity> userRoles = new List<UserRoleEntity>
            {
                new UserRoleEntity { UserId = 1, RoleId = 1}
            };

#endregion






            

            AddOrUpdate(context, m => new { m.ParentId, m.Name, m.Type }, menus.ToArray());

            AddOrUpdate(context, m => m.Name, roles.ToArray());

            AddOrUpdate(context, m => new { m.UserId, m.RoleId }, userRoles.ToArray());

            AddOrUpdate(context, m => new { m.MenuId, m.RoleId }, rolesMenus.ToArray());

            {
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

                AddOrUpdate(context, m => m.LoginName, user.ToArray());
            }

        }

#region Private

        // 修改时间：2026-03-31  修改原因：新增幂等方法，为已部署环境动态补充错误日志管理菜单
        /// <summary>
        /// 增量添加错误日志管理菜单（幂等：仅在菜单不存在时添加，防止重复执行）
        /// </summary>
// 修改时间：2026-03-31  修改原因：改为创建独立"日志文件"一级菜单，原"日志查看"父菜单在部分环境下不存在
        private void SeedErrorLogMenu(LTControlServerContext context)
        {
            const string menuUrl = "/Adm/ErrorLog/Index";
            const string parentMenuName = "日志文件";
            const string childMenuName = "日志文件";

            // 仅对已有数据的环境运行增量迁移，新环境由完整 Seed 负责，避免 Id 序号冲突
            if (!context.Set<UserEntity>().Any())
            {
                return;
            }

            // 检查子菜单是否已存在，已存在则跳过，防止重复添加
            bool exists = context.Set<MenuEntity>().Any(m => m.Url == menuUrl);
            if (exists)
            {
                return;
            }

            // 查找或创建"日志文件"一级菜单
            var logParent = context.Set<MenuEntity>()
                .FirstOrDefault(m => m.Name == parentMenuName && m.Type == 1);
            if (logParent == null)
            {
                // 取现有一级菜单的最大 Order，新菜单排在末尾
                int maxLevel1Order = context.Set<MenuEntity>()
                    .Where(m => m.Type == 1)
                    .Select(m => (int?)m.Order)
                    .Max() ?? 0;

                logParent = new MenuEntity
                {
                    ParentId = 0,
                    Name = parentMenuName,
                    Url = "#",
                    Type = 1,
                    CreateDateTime = DateTime.Now,
                    Order = maxLevel1Order + 1
                };
                context.Set<MenuEntity>().Add(logParent);
                context.SaveChanges(); // 保存以获取自动生成的 Id

                // 为管理员角色（RoleId=1）绑定一级菜单权限
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = logParent.Id });
                context.SaveChanges();
            }

            // 在"日志文件"一级菜单下添加"日志文件"子菜单
            var errorLogMenu = new MenuEntity
            {
                ParentId = logParent.Id,
                Name = childMenuName,
                Url = menuUrl,
                Type = 2,
                CreateDateTime = DateTime.Now,
                Order = 1
            };
            context.Set<MenuEntity>().Add(errorLogMenu);
            context.SaveChanges(); // 保存以获取自动生成的 Id

            // 为管理员角色（RoleId=1）绑定子菜单权限
            bool roleMenuExists = context.Set<RoleMenuEntity>()
                .Any(rm => rm.RoleId == 1 && rm.MenuId == errorLogMenu.Id);
            if (!roleMenuExists)
            {
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = errorLogMenu.Id });
                context.SaveChanges();
            }
        }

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

        // 修改时间：2026-04-15  修改原因：将"隐私升级"移入"配置管理"模块，移除独立的"隐私政策管理"模块
        private void SeedPrivacyConfigMenu(LTControlServerContext context)
        {
            const string menuUrl = "/Adm/PrivacyConfig/Index";
            const string configModuleName = "配置管理";
            const string childMenuName = "隐私升级";
            const string oldModuleName = "隐私政策管理";

            if (!context.Set<UserEntity>().Any())
                return;

            // 如果菜单URL已存在，检查是否在正确的父节点（配置管理）下
            var existingMenu = context.Set<MenuEntity>()
                .FirstOrDefault(m => m.Url == menuUrl && !m.IsDeleted);
            if (existingMenu != null)
            {
                // 检查是否已在"配置管理"下
                var configModule = context.Set<MenuEntity>()
                    .FirstOrDefault(m => m.Name == configModuleName && m.Type == 1 && !m.IsDeleted);
                if (configModule != null && existingMenu.ParentId == configModule.Id)
                {
                    // 确保名字是"隐私升级"
                    if (existingMenu.Name != childMenuName)
                    {
                        existingMenu.Name = childMenuName;
                        context.SaveChanges();
                    }
                    // 已在正确位置，清理旧模块后返回
                    CleanupOldPrivacyModule(context, oldModuleName);
                    return;
                }

                // 菜单在旧的"隐私政策管理"下，需要迁移
                if (configModule == null)
                {
                    // "配置管理"模块不存在（不太可能），跳过
                    return;
                }

                // 把已有菜单移到"配置管理"下并改名
                existingMenu.ParentId = configModule.Id;
                existingMenu.Name = childMenuName;
                existingMenu.UpdateDateTime = DateTime.Now;
                context.SaveChanges();

                CleanupOldPrivacyModule(context, oldModuleName);
                return;
            }

            // 菜单不存在，在"配置管理"下新建
            var parent = context.Set<MenuEntity>()
                .FirstOrDefault(m => m.Name == configModuleName && m.Type == 1 && !m.IsDeleted);
            if (parent == null)
                return; // 配置管理模块不存在则跳过

            int maxOrder = context.Set<MenuEntity>()
                .Where(m => m.ParentId == parent.Id && m.Type == 2 && !m.IsDeleted)
                .Select(m => (int?)m.Order)
                .Max() ?? 0;

            var child = new MenuEntity
            {
                ParentId = parent.Id,
                Name = childMenuName,
                Url = menuUrl,
                Type = 2,
                CreateDateTime = DateTime.Now,
                Order = maxOrder + 1
            };
            context.Set<MenuEntity>().Add(child);
            context.SaveChanges();

            if (!context.Set<RoleMenuEntity>().Any(rm => rm.RoleId == 1 && rm.MenuId == child.Id))
            {
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = child.Id });
                context.SaveChanges();
            }

            CleanupOldPrivacyModule(context, oldModuleName);
        }

        /// <summary>
        /// 清理旧的"隐私政策管理"独立模块（软删除）
        /// 修改时间：2026-04-15
        /// </summary>
        private void CleanupOldPrivacyModule(LTControlServerContext context, string oldModuleName)
        {
            var oldModule = context.Set<MenuEntity>()
                .FirstOrDefault(m => m.Name == oldModuleName && m.Type == 1 && !m.IsDeleted);
            if (oldModule == null)
                return;

            // 软删除旧模块下的所有子菜单
            var oldChildren = context.Set<MenuEntity>()
                .Where(m => m.ParentId == oldModule.Id && !m.IsDeleted)
                .ToList();
            foreach (var c in oldChildren)
            {
                c.IsDeleted = true;
                c.UpdateDateTime = DateTime.Now;
            }

            // 软删除旧模块本身
            oldModule.IsDeleted = true;
            oldModule.UpdateDateTime = DateTime.Now;
            context.SaveChanges();
        }

        // 修改时间：2026-04-14  修改原因：增量添加用户数据查看菜单及角色权限
        private void SeedUserDataMenu(LTControlServerContext context)
        {
            const string collectionUrl = "/Adm/UserData/CollectionRecords";
            const string inspectionUrl = "/Adm/UserData/InspectionRecords";
            const string parentMenuName = "用户数据";

            if (!context.Set<UserEntity>().Any())
                return;

            if (context.Set<MenuEntity>().Any(m => m.Url == collectionUrl))
                return;

            var parent = context.Set<MenuEntity>()
                .FirstOrDefault(m => m.Name == parentMenuName && m.Type == 1);
            if (parent == null)
            {
                int maxOrder = context.Set<MenuEntity>()
                    .Where(m => m.Type == 1)
                    .Select(m => (int?)m.Order)
                    .Max() ?? 0;

                parent = new MenuEntity
                {
                    ParentId = 0,
                    Name = parentMenuName,
                    Url = "#",
                    Type = 1,
                    CreateDateTime = DateTime.Now,
                    Order = maxOrder + 1
                };
                context.Set<MenuEntity>().Add(parent);
                context.SaveChanges();

                // 管理员
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = parent.Id });
                // 普通用户
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 2, MenuId = parent.Id });
                context.SaveChanges();
            }

            // 采集记录
            var collection = new MenuEntity
            {
                ParentId = parent.Id,
                Name = "采集记录",
                Url = collectionUrl,
                Type = 2,
                CreateDateTime = DateTime.Now,
                Order = 1
            };
            context.Set<MenuEntity>().Add(collection);
            context.SaveChanges();

            context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = collection.Id });
            context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 2, MenuId = collection.Id });
            context.SaveChanges();

            // 巡检记录
            if (!context.Set<MenuEntity>().Any(m => m.Url == inspectionUrl))
            {
                var inspection = new MenuEntity
                {
                    ParentId = parent.Id,
                    Name = "巡检记录",
                    Url = inspectionUrl,
                    Type = 2,
                    CreateDateTime = DateTime.Now,
                    Order = 2
                };
                context.Set<MenuEntity>().Add(inspection);
                context.SaveChanges();

                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 1, MenuId = inspection.Id });
                context.Set<RoleMenuEntity>().Add(new RoleMenuEntity { RoleId = 2, MenuId = inspection.Id });
                context.SaveChanges();
            }
        }

        // 修改时间：2026-04-14  修改原因：增量添加隐私政策版本配置项
        private void SeedPrivacyPolicyVersion(LTControlServerContext context)
        {
            if (!context.Set<UserEntity>().Any())
                return;

            if (context.Set<SettingConfigEntity>().Any(s => s.Code == "PrivacyPolicyVersion" && !s.IsDeleted))
                return;

            var config = new SettingConfigEntity
            {
                Code = "PrivacyPolicyVersion",
                Name = "隐私政策版本",
                Version = "1.0",
                FileMD5 = "",
                FileName = "",
                FilePath = ""
            };
            context.Set<SettingConfigEntity>().Add(config);
            context.SaveChanges();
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
