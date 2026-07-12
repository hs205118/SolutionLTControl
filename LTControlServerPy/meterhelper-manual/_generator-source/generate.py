# -*- coding: utf-8 -*-
"""
MeterHelper 用户手册 / 管理员手册 静态站点生成脚本。
运行一次即可在 build/ 目录下生成可直接部署的静态网页。
每个章节独立成一个子目录（index.html + images/），后续修改某一章节
只需要编辑对应目录下的文件，不影响其它章节。
"""
import os
import shutil

ROOT = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(ROOT, "build")


# ---------------------------------------------------------------------------
# 基础 HTML 片段生成函数
# ---------------------------------------------------------------------------

def shot(hint, filename):
    """生成截图占位框"""
    return f'''
    <div class="screenshot-placeholder">
      <span class="icon">🖼️</span>
      建议在此插入截图：{hint}<br>
      <code>images/{filename}</code>
    </div>'''


def step(num, title, why, detail, shot_html="", extra_html=""):
    return f'''
    <div class="step">
      <div class="step-num">{num}</div>
      <div class="step-body">
        <h4>{title}</h4>
        <div class="op-detail">{detail}</div>
        {shot_html}
        {extra_html}
        <div class="why"><b>设计目的 / 为什么这样设计：</b>{why}</div>
      </div>
    </div>'''


def purpose_box(text):
    return f'<div class="purpose-box"><span class="label">📌 本章目的</span>{text}</div>'


def warn_box(text, title="注意"):
    return f'<div class="warn-box"><span class="label">⚠️ {title}</span>{text}</div>'


def danger_box(text, title="风险提示"):
    return f'<div class="danger-box"><span class="label">🛑 {title}</span>{text}</div>'


def ok_box(text, title="建议"):
    return f'<div class="ok-box"><span class="label">✅ {title}</span>{text}</div>'


def compare_table(headers, rows):
    th = "".join(f"<th>{h}</th>" for h in headers)
    trs = ""
    for row in rows:
        tds = "".join(f"<td>{c}</td>" for c in row)
        trs += f"<tr>{tds}</tr>"
    return f'<table class="compare"><thead><tr>{th}</tr></thead><tbody>{trs}</tbody></table>'


def field_table(rows):
    trs = "".join(f"<tr><th>{k}</th><td>{v}</td></tr>" for k, v in rows)
    return f'<table class="field-table"><tbody>{trs}</tbody></table>'


def faq(items):
    html = ""
    for q, a in items:
        html += f'<div class="faq-item"><div class="q">Q：{q}</div><div class="a">A：{a}</div></div>'
    return html


PAGE_TMPL = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>{title} - MeterHelper 手册</title>
<link rel="stylesheet" href="{css_path}">
</head>
<body>
<div class="layout">
  <aside class="sidebar">
    <div class="brand">
      <a href="{home_path}">MeterHelper 手册</a>
      <div class="sub">{guide_name}</div>
    </div>
    <a class="back-link" href="{guide_index_path}">&larr; 返回《{guide_name}》目录</a>
    <nav>
      {nav_html}
    </nav>
  </aside>
  <main class="content">
    <h1>{title}</h1>
    <div class="chapter-meta">{guide_name} · 第 {chapter_no} 章{tag_html}</div>
    {body}
    <div class="chapter-nav">
      <div>{prev_html}</div>
      <div>{next_html}</div>
    </div>
  </main>
</div>
</body>
</html>
"""


def build_nav(chapters, current_key, depth_prefix):
    html = ""
    for c in chapters:
        cls = "active" if c["key"] == current_key else ""
        html += f'<a class="{cls}" href="{depth_prefix}{c["key"]}/index.html">{c["no"]}. {c["nav_title"]}</a>\n'
    return html


def write_chapter(guide, chapters, idx, out_dir):
    c = chapters[idx]
    nav_html = build_nav(chapters, c["key"], "../")
    prev_html = f'<a href="../{chapters[idx-1]["key"]}/index.html">&larr; 上一章：{chapters[idx-1]["nav_title"]}</a>' if idx > 0 else ""
    next_html = f'<a href="../{chapters[idx+1]["key"]}/index.html">下一章：{chapters[idx+1]["nav_title"]} &rarr;</a>' if idx < len(chapters) - 1 else f'<a href="../index.html">返回目录 &rarr;</a>'
    tag_html = f'<span class="tag">{c["tag"]}</span>' if c.get("tag") else ""
    html = PAGE_TMPL.format(
        title=c["title"],
        css_path="../../assets/css/style.css",
        home_path="../../index.html",
        guide_name=guide["name"],
        guide_index_path="../index.html",
        nav_html=nav_html,
        chapter_no=c["no"],
        tag_html=tag_html,
        body=c["body"],
        prev_html=prev_html,
        next_html=next_html,
    )
    chapter_dir = os.path.join(out_dir, c["key"])
    os.makedirs(os.path.join(chapter_dir, "images"), exist_ok=True)
    with open(os.path.join(chapter_dir, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)
    with open(os.path.join(chapter_dir, "images", "README.txt"), "w", encoding="utf-8") as f:
        f.write("将本章节对应的截图放入本目录，并按文中 images/xxx.png 命名即可自动显示。\n")


GUIDE_INDEX_TMPL = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>{name} - MeterHelper 手册</title>
<link rel="stylesheet" href="../assets/css/style.css">
</head>
<body>
<div class="layout">
  <aside class="sidebar">
    <div class="brand">
      <a href="../index.html">MeterHelper 手册</a>
      <div class="sub">{name}</div>
    </div>
    <a class="back-link" href="../index.html">&larr; 返回手册首页</a>
    <nav>
      {nav_html}
    </nav>
  </aside>
  <main class="content">
    <h1>{name}</h1>
    <div class="chapter-meta">{desc}</div>
    {intro}
    <div class="toc-grid">
      {cards}
    </div>
  </main>
</div>
</body>
</html>
"""


def write_guide_index(guide, chapters, out_dir):
    nav_html = build_nav(chapters, None, "")
    cards = ""
    for c in chapters:
        cards += f'''<a class="toc-card" href="{c["key"]}/index.html" style="text-decoration:none;">
          <div class="num">第 {c["no"]} 章</div>
          <h3>{c["nav_title"]}</h3>
          <p>{c["summary"]}</p>
        </a>'''
    html = GUIDE_INDEX_TMPL.format(
        name=guide["name"], desc=guide["desc"], intro=guide["intro"],
        nav_html=nav_html, cards=cards,
    )
    with open(os.path.join(out_dir, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)


SITE_INDEX_TMPL = """<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>MeterHelper 使用手册</title>
<link rel="stylesheet" href="assets/css/style.css">
</head>
<body>
<div class="landing">
  <h1>MeterHelper 使用手册</h1>
  <p style="color:#6b7280;">meterhelper.cn 设备数据管理平台 &middot; 图文使用说明</p>
  <div class="choices">
    <div class="choice">
      <h2>🛠️ 管理员手册</h2>
      <p>面向网站后台管理员：账号与设备管理、会员卡密、支付渠道、系统参数配置、监控看板、日志与安全建议等。</p>
      <a class="btn" href="admin-guide/index.html">进入管理员手册 →</a>
    </div>
    <div class="choice">
      <h2>📱 普通用户手册</h2>
      <p>面向手机 APP 端用户：注册登录、连接设备采集数据、巡检、报表导出、数据同步、会员激活等。</p>
      <a class="btn" href="user-guide/index.html">进入用户手册 →</a>
    </div>
  </div>
</div>
</body>
</html>
"""


def main():
    if os.path.exists(BUILD):
        shutil.rmtree(BUILD)
    os.makedirs(BUILD)
    shutil.copytree(os.path.join(ROOT, "assets"), os.path.join(BUILD, "assets"))

    with open(os.path.join(BUILD, "index.html"), "w", encoding="utf-8") as f:
        f.write(SITE_INDEX_TMPL)

    import admin_content
    import user_content

    admin_guide, admin_chapters = admin_content.build(step, purpose_box, warn_box, danger_box, ok_box,
                                                        compare_table, field_table, faq, shot)
    admin_dir = os.path.join(BUILD, "admin-guide")
    os.makedirs(admin_dir, exist_ok=True)
    write_guide_index(admin_guide, admin_chapters, admin_dir)
    for i in range(len(admin_chapters)):
        write_chapter(admin_guide, admin_chapters, i, admin_dir)

    user_guide, user_chapters = user_content.build(step, purpose_box, warn_box, danger_box, ok_box,
                                                     compare_table, field_table, faq, shot)
    user_dir = os.path.join(BUILD, "user-guide")
    os.makedirs(user_dir, exist_ok=True)
    write_guide_index(user_guide, user_chapters, user_dir)
    for i in range(len(user_chapters)):
        write_chapter(user_guide, user_chapters, i, user_dir)

    print("生成完成:", BUILD)


if __name__ == "__main__":
    main()
