# Compass 到学校级平台的差距

Compass 已有学校注册与审核、学生登录、资源卡片、校内动态、好友聊天和个人校历。下一块是学校的班级与名册。班级关系建好后，老师才能点名、布置作业和评分，学生打开同一个班级就能看今天的安排、交作业和看反馈。

## 功能对照

| 模块 | Compass 现在 | 学校还需要 |
| --- | --- | --- |
| 学生信息系统（SIS） | 学校、账号、显示姓名、年级 | 学年与学期、学籍、班级与任课老师、学生名册、家长与学生的绑定、导入导出、转班与离校记录 |
| 我的日程 | 个人 WebCal、事件视图、毕业要求清单 | 由学校维护的课表、轮换日、临时换教室、选课申请与审批，以及把班级、作业截止日和校历汇总的 My Day |
| 出勤 | 个人日历 | 老师按实际班次点名，录入缺席与迟到；办公室记录请假和更正；学生与关联家长查看自己的记录；异常提醒和统计 |
| 作业与提交（LMS） | 动态、聊天里的图片 | 老师按班级发布作业与截止时间；学生上传文件或填写答案；提交回执、迟交、重交、在线反馈与评分 |
| 成绩与学业记录 | 课程目录入口、学生自填毕业进度 | 成绩册、权重和评分量规、成绩发布、成绩单、修课和学分记录，从正式成绩更新毕业进度 |
| 资源与沟通 | 资源卡片、校内动态、个人聊天 | 校方公告、推送和未读提醒、学生／家长／教职工各自可见的资源板、年级与班级目录、关键通知的送达记录 |
| 招生与校务 | 学校申请加入 Compass | 招生申请、材料和面试、录取与续读、合同和表单；完整学校套件还涉及学费、助学金、财务和校友发展 |

Blackbaud 把课程、名册、出勤和成绩归在 SIS，把作业、提交、反馈与评分归在 LMS。它的整校方案还覆盖家庭入口、招生、学费、财务与募款。 [Blackbaud K–12 产品](https://www.blackbaud.com/solutions/organizational-and-program-management/education-management/k-12) · [整校方案](https://www.blackbaud.com/industry-insights/resources/k-12-schools/infographic-blackbaud-s-total-school-solution)

它的资源板用于手册、站点入口、校内服务和应急信息，管理员按学生、家长、教师等身份控制可见范围。Compass 的这一版先做校内资源卡和学校管理员发布入口。 [Blackbaud 资源板](https://webfiles-sc1.blackbaud.com/files/support/helpfiles/education/k12/full-help/content/bb-core-resource-boards.html)

## 建议的试点顺序

1. **学校结构和权限。** 选一所试点学校，先导入一个学期和几个班的名册。校方指定老师、学生、家长和教务账号。以学校、班级和已验证关系限制数据访问，记录权限变化和敏感操作。
2. **班级、My Day 和出勤。** 学生能看到今天的课，老师打开同一班次点名，办公室能更正，学生和关联家长能看到自己的记录。先验收调课、迟到、请假、代课和重试保存。 [Blackbaud 出勤流程](https://webfiles-sc1.blackbaud.com/files/support/helpfiles/education/k12/panel/content/sis-attendance.html)
3. **一次完整的作业闭环。** 老师发布，学生提交文件或答案并收到回执，老师批改和退回，学生收到反馈。测试作业截止时间、重交记录、文件权限和网络重试。 [Blackbaud 作业详情](https://webfiles-sc1.blackbaud.com/files/support/helpfiles/education/k12/full-help/content/lms-student-assignment-details.html)
4. **扩到家长和教务。** 完成正式的家长绑定、通知、成绩册、成绩单和历史记录迁移，再评估招生、缴费及其他校务模块。让学校能够导出数据，并能恢复误操作。

## Firebase 起点

资源卡存放在 `schools/{schoolId}/resources/{resourceId}`。同校通过验证的成员可以读，学校登记的管理员可以发布。试点阶段可沿用学校边界，增加学期、班级、名册、出勤和作业集合，并对教师任课关系、家长绑定、作业附件和评分分别定义读写权限。
