# 小家库存 · GitHub Pages 部署包

这个文件夹里的网页可以部署到 GitHub Pages，并安装到手机主屏幕。

## 部署步骤

1. 在 GitHub 新建一个仓库，把本文件夹里的全部内容上传到仓库根目录。
2. 在仓库的 **Settings → Pages** 中，将发布来源设为 **GitHub Actions**。
3. 推送到 main 分支，等待 **Actions** 里的 “Publish to GitHub Pages” 完成。
4. 在 **Settings → Pages** 获取网址，用手机浏览器打开，然后选择“添加到主屏幕”或“安装应用”。

页面使用本地浏览器存储库存、提醒和出入库记录，并可离线打开。库存加减和新增物品会记录为出库或入库，可按名称、类型、日期查询。

## 家庭共享

已连接 Supabase 云端。打开页面底部“家庭”，创建家庭空间并把邀请码发给家人；家人用同一页面输入邀请码加入。联网时自动同步库存、提醒和出入库记录；离线时仍保存在本机，联网后同步。家庭数据通过 Supabase Auth 和 Row Level Security 按邀请码成员隔离。

数据库结构和访问规则见 `supabase-schema.sql`。Supabase 项目连接参数位于 `index.html` 的前端配置中，代码只使用 publishable key，不得放入 secret/service-role key。

