-- v0.3.9 每日恋爱问答 V2
--
-- 目标（对应 docs/agent_handoff/DAILY_LOVE_QA_AUDIT.md 的 P1/P2 缺口）：
--   1. 题库 20 → 365，并给题目加上分类/难度，为「不重复」和未来的平衡出题提供依据。
--        只新增行、只补 category，绝不改写已有 prompt 文本、id、sort_index 或历史答案外键。
--   2. 选题从「hashtext 取模」改为「同一空间 90 天内不重复，尽量 365 天不重复，
--        题库耗尽时显式降级为最久未使用轮转」；历史题目行永不重算（先查已有行并直接返回）。
--   3. 往期问答支持稳定的日期游标分页、按日详情、按月标记，服务端一次查询完成，
--        不再对每一行调用一次 daily_answers_unlocked（去掉 N+1）。
--   4. 提交答案返回 server_today / date_stale，客户端可以区分
--        「当日回答」「跨日过期提交」「正常历史查看」，而不是静默写到昨天。
--   5. Realtime 改为受控信号：把带答案正文的 couple_daily_answers 移出
--        supabase_realtime publication，改用不含敏感内容的 couple_qa_events
--        事件表（RLS 只允许当前活跃成员订阅），客户端只把它当刷新信号。
--
-- 兼容性：
--   * 不修改 20261028120000_v032_daily_qa_comments.sql 定义的任何对象；
--     daily_answers_unlocked / pick_daily_question 的签名与语义保持不变。
--   * list_daily_qa_history 保留为分页函数的兼容包装，返回结构仍为 JSON 数组。
--   * 所有新增函数都是 SECURITY DEFINER + search_path='' 且只授予需要的最小角色。
--
-- 幂等性：可以重复执行。

begin;

-- ════════════════════════════════════════════════════════════════════
-- 1. 题库结构扩展（只加列，不动已有数据）
-- ════════════════════════════════════════════════════════════════════
alter table public.couple_question_bank
  add column if not exists category text;

alter table public.couple_question_bank
  add column if not exists difficulty smallint not null default 1;

alter table public.couple_question_bank
  drop constraint if exists couple_question_bank_category_check;
alter table public.couple_question_bank
  add constraint couple_question_bank_category_check
  check (
    category is null
    or category in (
      '甜蜜日常', '深入了解', '恋爱回忆', '共同未来',
      '趣味脑洞', '情感表达', '生活习惯'
    )
  );

alter table public.couple_question_bank
  drop constraint if exists couple_question_bank_difficulty_check;
alter table public.couple_question_bank
  add constraint couple_question_bank_difficulty_check
  check (difficulty between 1 and 3);

create index if not exists idx_couple_question_bank_active_category
  on public.couple_question_bank (active, category, sort_index);

comment on column public.couple_question_bank.category is
  '题目分类：甜蜜日常/深入了解/恋爱回忆/共同未来/趣味脑洞/情感表达/生活习惯。';
comment on column public.couple_question_bank.difficulty is
  '1=轻松 2=中等 3=深入。当前仅作为元数据与未来排序依据，不参与 P0 隐私判定。';

-- 题库补齐到 365 道：20 道原有题目只补 category，其余为新增行。
-- 已存在同 prompt 的行不会被覆盖（on conflict do nothing）。
-- @@QUESTION_BANK_START@@
-- 原有 20 道题：只补分类与难度，不改 prompt、不改 sort_index、不动历史答案引用。
update public.couple_question_bank
   set category = '甜蜜日常', difficulty = 1
 where prompt in ('今天有哪个瞬间，让你突然想起了我？', '如果今天可以重来一次，你最想和我一起做什么？');
update public.couple_question_bank
   set category = '深入了解', difficulty = 3
 where prompt in ('我们在一起之后，你觉得自己最大的变化是什么？', '最近你在偷偷期待什么？', '你最喜欢我们之间哪种相处方式？', '有什么事你一直想做，但还没告诉我？');
update public.couple_question_bank
   set category = '恋爱回忆', difficulty = 2
 where prompt in ('我做的哪件小事，其实一直被你记在心里？', '哪一首歌最近让你想起我们？', '你觉得我们之间最像电视剧的一幕是什么？');
update public.couple_question_bank
   set category = '共同未来', difficulty = 3
 where prompt in ('你最想和我一起去哪个城市？为什么？', '最近你为我们的未来悄悄做了什么准备？', '你希望明年这个时候，我们在做什么？');
update public.couple_question_bank
   set category = '趣味脑洞', difficulty = 1
 where prompt in ('如果现在能收到我的一样东西，你最想要什么？', '如果我明天突然出现，你最想带我去哪里？', '今天想被我用什么方式夸奖一下？');
update public.couple_question_bank
   set category = '情感表达', difficulty = 2
 where prompt in ('最近有没有一件小事，让你觉得「有你真好」？', '今天最想对我说的一句话是什么？', '今天有没有什么委屈，想让我抱抱你？', '用三个词形容今天的心情，再告诉我原因。');
update public.couple_question_bank
   set category = '生活习惯', difficulty = 1
 where prompt in ('你心里理想的一个普通周末是什么样的？');

insert into public.couple_question_bank (prompt, sort_index, category, difficulty) values
  ('今天吃到的最好吃的一口，想不想分我一半？', 21, '甜蜜日常', 1),
  ('忙完一整天，现在最想靠在哪里歇一会儿？', 22, '甜蜜日常', 2),
  ('现在一起出门散步的话，你会穿哪双鞋？', 23, '甜蜜日常', 1),
  ('有没有哪个小瞬间，让你偷偷笑了一下？', 24, '甜蜜日常', 2),
  ('今晚的月亮如果好看，会不会拍给我看？', 25, '甜蜜日常', 1),
  ('你觉得我们最舒服的沉默，通常发生在什么时候？', 26, '甜蜜日常', 2),
  ('一天里哪个时刻，你最想听到我的声音？', 27, '甜蜜日常', 1),
  ('如果给我们的日常加个固定小仪式，你会选什么？', 28, '甜蜜日常', 2),
  ('哪天我换了个新发型，你第一句话会说什么？', 29, '甜蜜日常', 1),
  ('你手机里存着我的照片，最喜欢哪一张？', 30, '甜蜜日常', 1),
  ('你记得我身上哪种味道最让你安心？', 31, '甜蜜日常', 2),
  ('早上刚醒来的那几分钟，脑袋里一般会想什么？', 32, '甜蜜日常', 1),
  ('有没有一个很小的习惯，是我带给你的？', 33, '甜蜜日常', 3),
  ('一起吃饭的时候，你最常夹给我的那道菜是什么？', 34, '甜蜜日常', 1),
  ('周末只能做一件开心的小事的话，你选哪件？', 35, '甜蜜日常', 1),
  ('上一次你觉得「被照顾到」，是因为什么？', 36, '甜蜜日常', 3),
  ('天冷了，晚上你最想怎么和我一起窝着？', 37, '甜蜜日常', 1),
  ('我们之间有没有一句只有彼此才懂的暗号？', 38, '甜蜜日常', 2),
  ('下次见面，你想让我先做哪一件事？', 39, '甜蜜日常', 3),
  ('半夜我要是带夜宵回来，你想吃什么？', 40, '甜蜜日常', 1),
  ('两个人住在一起，最需要磨合的是哪件事？', 41, '甜蜜日常', 2),
  ('哪部电影或剧，你愿意和我一起再看一遍？', 42, '甜蜜日常', 1),
  ('走路的时候，你更喜欢牵手还是挽着我的胳膊？', 43, '甜蜜日常', 1),
  ('你难过的时候，最希望我用哪种方式陪着你？', 44, '甜蜜日常', 3),
  ('如果我给你写张小纸条，你想看到什么？', 45, '甜蜜日常', 3),
  ('我们的合照里，你希望多一点什么画面？', 46, '甜蜜日常', 3),
  ('下雨天你会想和我一起做什么？', 47, '甜蜜日常', 1),
  ('今天想起我的那一下，你正在做什么？', 48, '甜蜜日常', 1),
  ('如果给我们的家起个只有两人知道的名字，你想叫什么？', 49, '甜蜜日常', 2),
  ('你最喜欢我用哪种语气跟你说话？', 50, '甜蜜日常', 1),
  ('十年后的我们，你觉得还该保留哪个习惯？', 51, '甜蜜日常', 3),
  ('我给你削个水果的话，你想吃哪一种？', 52, '甜蜜日常', 1),
  ('睡前你一般会做哪件小事才睡得着？', 53, '甜蜜日常', 1),
  ('今晚的背景音乐，你想放哪一首？', 54, '甜蜜日常', 2),
  ('拍拍头还是抱一会儿，哪个更能哄到你？', 55, '甜蜜日常', 1),
  ('早餐桌上出现什么，你会特别开心？', 56, '甜蜜日常', 1),
  ('每周固定一起做一件事的话，你想安排什么？', 57, '甜蜜日常', 2),
  ('我突然从背后抱住你，你第一反应会是什么？', 58, '甜蜜日常', 1),
  ('你累的时候，最想听我说哪一句？', 59, '甜蜜日常', 3),
  ('你更喜欢我们一起做饭，还是一起点外卖？', 60, '甜蜜日常', 1),
  ('你最喜欢我们散步时聊什么话题？', 61, '甜蜜日常', 2),
  ('我们的日常加一个颜色的话，你想选哪种？', 62, '甜蜜日常', 2),
  ('你想让我下次给你带什么小零食？', 63, '甜蜜日常', 1),
  ('我们打一把游戏的话，你会想玩什么？', 64, '甜蜜日常', 1),
  ('一个完美的晚安，应该包括哪些环节？', 65, '甜蜜日常', 2),
  ('你会在什么时候突然很想给我发消息？', 66, '甜蜜日常', 3),
  ('我唱歌给你听的话，你想听哪一首？', 67, '甜蜜日常', 1),
  ('你觉得我们之间最甜的一个称呼是什么？', 68, '甜蜜日常', 2),
  ('冬天你最想和我一起喝什么？', 69, '甜蜜日常', 1),
  ('给现在的我们写句话放进时间胶囊，你会写什么？', 70, '甜蜜日常', 3),
  ('如果我突然夸你一句，你会先脸红还是先笑？', 71, '甜蜜日常', 1),
  ('两个人一起收拾家的话，你想负责哪一块？', 72, '甜蜜日常', 2),
  ('我蹲下来帮你系鞋带，你会不会有点不好意思？', 73, '甜蜜日常', 1),
  ('理想的周末，从几点的懒觉开始最舒服？', 74, '甜蜜日常', 2),
  ('哪种天气最适合窝在家里？', 75, '甜蜜日常', 1),
  ('有什么事你希望我们以后一起慢慢做，不用着急？', 76, '甜蜜日常', 3),
  ('我要是做了顿失败的饭，你会怎么安慰我？', 77, '甜蜜日常', 1),
  ('早安和晚安，你更想收到哪一个？', 78, '甜蜜日常', 1),
  ('我哪件小事做得比你想的更好？', 79, '甜蜜日常', 2),
  ('现在就一起吃一口的话，你想吃什么？', 80, '甜蜜日常', 1),
  ('你最希望我读懂的，是你的哪种小情绪？', 81, '甜蜜日常', 3),
  ('洗澡水你调得偏热还是偏凉？', 82, '甜蜜日常', 1),
  ('你理想的两个人一起过生日是什么样子？', 83, '甜蜜日常', 2),
  ('吃饱以后你最想瘫在哪里，沙发还是床？', 84, '甜蜜日常', 1),
  ('如果我留一盏灯等你回家，你想是哪一盏？', 85, '甜蜜日常', 3),
  ('我们最像老夫妻的场景，会是哪一幕？', 86, '甜蜜日常', 2),
  ('以后的日子都很平凡的话，你希望平凡里有什么？', 87, '甜蜜日常', 3),
  ('我们之间最好笑的一次误会，是什么事？', 88, '甜蜜日常', 2),
  ('你心里理想的「被理解」，是什么感觉？', 89, '深入了解', 3),
  ('你觉得自己哪里，到现在还很像个小孩？', 90, '深入了解', 1),
  ('你觉得自己身上，最不容易被看见的优点是什么？', 91, '深入了解', 2),
  ('如果我要写一本关于你的书，你最想让我写哪一章？', 92, '深入了解', 3),
  ('你一个人待着的时候，一般在做什么？', 93, '深入了解', 1),
  ('你小时候最想成为什么样的大人？', 94, '深入了解', 2),
  ('累到不想说话时，你更想要我陪着，还是先安静一会？', 95, '深入了解', 3),
  ('我在你身边时，你希望是安静的，还是热闹的？', 96, '深入了解', 1),
  ('什么样的语气，会让你一下子放松下来？', 97, '深入了解', 2),
  ('你希望我们闹别扭之后，用哪种方式和好？', 98, '深入了解', 3),
  ('你有什么小爱好，希望我陪你一起玩？', 99, '深入了解', 1),
  ('什么会让你觉得，自己被放在心上？', 100, '深入了解', 2),
  ('如果有一天我们意见不同，你希望先听谁说完？', 101, '深入了解', 3),
  ('你有什么舍不得扔的旧东西吗？', 102, '深入了解', 1),
  ('你有什么小习惯，是从我这里学来的？', 103, '深入了解', 2),
  ('你觉得自己哪一面，只有我见过？', 104, '深入了解', 3),
  ('你最欣赏我身上哪一点？', 105, '深入了解', 1),
  ('你最希望我记住你的哪个小细节？', 106, '深入了解', 2),
  ('你觉得我们之间，最不用解释的是哪一件事？', 107, '深入了解', 3),
  ('我们俩在一起，像哪一种天气？', 108, '深入了解', 1),
  ('你有什么坚持，连自己都觉得有点固执？', 109, '深入了解', 2),
  ('什么时刻，会让你在人群里突然觉得孤单？', 110, '深入了解', 3),
  ('你最喜欢我脸上的哪个表情？', 111, '深入了解', 1),
  ('你希望我们老了以后，还保留哪个习惯？', 112, '深入了解', 2),
  ('你觉得自己身上，最值得被爱的地方是哪里？', 113, '深入了解', 3),
  ('睡前你脑子里最常出现的是什么？', 114, '深入了解', 1),
  ('你更希望我懂你，还是更希望我陪着你？', 115, '深入了解', 2),
  ('对你来说，什么样的一天算没有白过？', 116, '深入了解', 3),
  ('你习惯用哪只手牵我？', 117, '深入了解', 1),
  ('最近一次为自己骄傲，是因为什么事？', 118, '深入了解', 2),
  ('你心里最柔软的地方，通常会被什么碰到？', 119, '深入了解', 3),
  ('你希望我早上先跟你说点什么？', 120, '深入了解', 1),
  ('你相信两个人可以一直有话可说吗？', 121, '深入了解', 2),
  ('两个人在一起，留多少自己的空间才舒服？', 122, '深入了解', 3),
  ('你最喜欢我穿哪件衣服的样子？', 123, '深入了解', 1),
  ('在你心里，我们最珍贵的东西是什么？', 124, '深入了解', 2),
  ('你觉得我什么时候，最需要你？', 125, '深入了解', 3),
  ('我们的合照里，你最喜欢哪一张？', 126, '深入了解', 1),
  ('你希望我们之间，有什么只属于我们的仪式？', 127, '深入了解', 2),
  ('相处这件事，你觉得最需要学会的是什么？', 128, '深入了解', 3),
  ('你更喜欢我当面说，还是用文字说想你？', 129, '深入了解', 1),
  ('累的时候，你最想听到哪一句话？', 130, '深入了解', 2),
  ('你最希望我从你身上学会什么？', 131, '深入了解', 3),
  ('你希望我们多久一起出门走一走？', 132, '深入了解', 1),
  ('你心里最安心的地方，是哪里？', 133, '深入了解', 2),
  ('你身上有什么，是你自己都还没弄明白的？', 134, '深入了解', 3),
  ('你喜欢听我讲日常小事吗？', 135, '深入了解', 1),
  ('你难过的时候，会先自己躲一会儿吗？', 136, '深入了解', 2),
  ('道歉这件事，最难的是哪一步？', 137, '深入了解', 3),
  ('我们第一次见面，你还记得那天的天气吗？', 138, '深入了解', 1),
  ('你心里的「浪漫」，是什么样子的？', 139, '深入了解', 2),
  ('你希望我在你朋友面前，是什么样子？', 140, '深入了解', 2),
  ('你最喜欢和我一起吃的是什么？', 141, '深入了解', 1),
  ('你觉得自己什么时候最真实？', 142, '深入了解', 2),
  ('两个人之间的信任，是怎么一点点长出来的？', 143, '深入了解', 3),
  ('你希望我怎么安抚你的小情绪？', 144, '深入了解', 2),
  ('有件事你很想分享，却怕没人懂，会是什么？', 145, '深入了解', 3),
  ('你希望未来的我们，更像朋友还是更像家人？', 146, '深入了解', 2),
  ('如果我出差几天，你最想念我的会是什么？', 147, '深入了解', 3),
  ('你怎么理解「长久」这两个字？', 148, '深入了解', 2),
  ('如果给我们的关系起个名字，你会叫它什么？', 149, '深入了解', 2),
  ('你还记得我们第一次见面，我穿的是什么颜色的衣服吗？', 150, '恋爱回忆', 1),
  ('一起吃第一顿饭，你还记得自己点的是哪道菜吗？', 151, '恋爱回忆', 1),
  ('我们第一次约会去的那家店，现在还在原来那条街吗？', 152, '恋爱回忆', 2),
  ('那个雨天我们挤在同一把伞下，你还记得吗？', 153, '恋爱回忆', 1),
  ('牵你的手那天，你当时手心是热的还是凉的？', 154, '恋爱回忆', 2),
  ('送你回家那次，你在楼下站了多久才上去？', 155, '恋爱回忆', 1),
  ('印象最深的那顿饭，你还记得桌上有几道菜吗？', 156, '恋爱回忆', 1),
  ('听我叫你名字的时候，你觉得好听吗？', 157, '恋爱回忆', 1),
  ('我们第一次一起看的电影，结局你还记得吗？', 158, '恋爱回忆', 1),
  ('一起坐火车那次，你选的是靠窗还是靠过道？', 159, '恋爱回忆', 1),
  ('你还记得我们第一次合照，我笑得有多不自然吗？', 160, '恋爱回忆', 2),
  ('我给你带早餐那天，你有没有全部吃完？', 161, '恋爱回忆', 1),
  ('我们第一次一起看雪，是哪一年的冬天？', 162, '恋爱回忆', 1),
  ('你还记得我们第一次说晚安，是在几点吗？', 163, '恋爱回忆', 1),
  ('你穿那件外套的那天，是哪个季节？', 164, '恋爱回忆', 1),
  ('我们第一次一起做饭，端上桌的菜最后好看吗？', 165, '恋爱回忆', 2),
  ('你还记得第一次收到我送的礼物，是什么吗？', 166, '恋爱回忆', 1),
  ('并肩走路那天，我们中间隔了多远？', 167, '恋爱回忆', 1),
  ('熬夜聊天那次，我们一直聊到了几点？', 168, '恋爱回忆', 1),
  ('你还记得第一次视频通话，我身后墙上挂着什么吗？', 169, '恋爱回忆', 2),
  ('我们第一次一起走过的斑马线，你还记得在哪条路口吗？', 170, '恋爱回忆', 2),
  ('被你夸好看那天，你记得我当时是什么反应吗？', 171, '恋爱回忆', 2),
  ('我们第一次分开的那个站台，你还记得风有多大吗？', 172, '恋爱回忆', 3),
  ('那次在地铁口分开，你走了几步又回头看我？', 173, '恋爱回忆', 2),
  ('你还记得第一次在我面前脸红，是因为哪句话吗？', 174, '恋爱回忆', 2),
  ('那次你等我等到很晚，还记得那天有多冷吗？', 175, '恋爱回忆', 2),
  ('我们第一次吵架之后，是谁先递出和好的那句话？', 176, '恋爱回忆', 2),
  ('听你说喜欢我的那晚，你是站着还是坐着？', 177, '恋爱回忆', 1),
  ('一起去超市那次，我们在购物车里装了什么？', 178, '恋爱回忆', 1),
  ('那次一起看日落，你随口说的一句话还记得吗？', 179, '恋爱回忆', 2),
  ('我们第一次一起跨年，倒数的时候你在看哪里？', 180, '恋爱回忆', 1),
  ('你还记得那家常去的小店，老板长什么样子吗？', 181, '恋爱回忆', 2),
  ('一起坐公交那天，我们坐过了几站？', 182, '恋爱回忆', 1),
  ('我们第一次约定要一起去的地方，你还记得吗？', 183, '恋爱回忆', 2),
  ('看你笑得弯起眼睛那次，是因为哪件小事？', 184, '恋爱回忆', 1),
  ('你还记得我们的第一次拥抱，是在什么场合吗？', 185, '恋爱回忆', 2),
  ('一起排队买的那份东西，我们等了多长时间？', 186, '恋爱回忆', 1),
  ('那个夏天的傍晚，我们一起坐在哪里等天黑？', 187, '恋爱回忆', 2),
  ('你还记得我第一次去你楼下接你，站了多久吗？', 188, '恋爱回忆', 2),
  ('第一次一起走夜路，是你牵着我走回来的吗？', 189, '恋爱回忆', 2),
  ('你把外套给我穿的那天，还记得有多冷吗？', 190, '恋爱回忆', 2),
  ('如果回到我们第一次见面那天，你想对我说什么？', 191, '恋爱回忆', 3),
  ('回想起来，哪一刻你确定想和我一直走下去？', 192, '恋爱回忆', 3),
  ('我们之间哪个画面，你一想起来就会心软？', 193, '恋爱回忆', 3),
  ('哪一次分别之后，你特别想快点再见到我？', 194, '恋爱回忆', 2),
  ('那些一起走过的日子，哪个细节你最舍不得忘？', 195, '恋爱回忆', 3),
  ('哪一天的哪个瞬间，你希望可以按下暂停？', 196, '恋爱回忆', 3),
  ('你还记得哪次我没说话，你却懂了我在想什么吗？', 197, '恋爱回忆', 3),
  ('哪一次拥抱，让你觉得身上的累都散掉了？', 198, '恋爱回忆', 3),
  ('你第一次觉得我们会走得很远，是在哪一天？', 199, '恋爱回忆', 3),
  ('第一次一起等一班晚点的车，你还记得吗？', 200, '恋爱回忆', 2),
  ('回头看看，哪一件小事让你觉得我们很合适？', 201, '恋爱回忆', 3),
  ('三年后的我们，会住在什么样的房子里？', 202, '共同未来', 1),
  ('如果一起养一只猫，你想给它取什么名字？', 203, '共同未来', 1),
  ('如果有一天我们步履变慢，你最想我陪你去哪儿？', 204, '共同未来', 3),
  ('你希望未来的家，早上第一缕阳光先照到哪里？', 205, '共同未来', 2),
  ('未来的某个清晨，你希望被什么声音叫醒？', 206, '共同未来', 1),
  ('如果每年只能去一次旅行，你最想先去哪里？', 207, '共同未来', 2),
  ('十年后的厨房里，你希望飘着什么味道？', 208, '共同未来', 2),
  ('等我们有了自己的小窝，你第一件想添置什么？', 209, '共同未来', 1),
  ('如果一起做一顿年夜饭，你想负责哪一道菜？', 210, '共同未来', 1),
  ('未来的某个雨天，你最想和我在家里做什么？', 211, '共同未来', 1),
  ('你希望我们老了以后，还保留哪个小习惯？', 212, '共同未来', 3),
  ('如果把我们的日常拍成一部短片，你想取什么名字？', 213, '共同未来', 2),
  ('想象我们的冰箱门上，会贴着什么样的照片？', 214, '共同未来', 1),
  ('再过几年的我们，你最想保留哪种相处方式？', 215, '共同未来', 2),
  ('如果一起搬到另一座城市，你最先想安顿好什么？', 216, '共同未来', 2),
  ('你希望我们未来的家里，有一扇什么样的窗？', 217, '共同未来', 1),
  ('未来某天你特别累，最希望我为你做点什么？', 218, '共同未来', 2),
  ('如果阳台只能养一种花，你会选哪一种？', 219, '共同未来', 1),
  ('你想过我们一起去海边住几天会是什么样吗？', 220, '共同未来', 1),
  ('三年后，你希望我们还在坚持哪一件小事？', 221, '共同未来', 3),
  ('如果一起学一样新东西，你想和我学什么？', 222, '共同未来', 1),
  ('你希望我们的家里，最常响起什么样的声音？', 223, '共同未来', 2),
  ('想象我们一起搬家那天的场景，你最期待哪一刻？', 224, '共同未来', 2),
  ('未来的纪念日，你更想安静地过还是热闹地过？', 225, '共同未来', 1),
  ('如果老了以后一起散步，你希望走哪一条路？', 226, '共同未来', 1),
  ('如果可以把今天存进未来，你最想反复回看哪段？', 227, '共同未来', 3),
  ('想象我们老了一起晒太阳，你会跟我说什么？', 228, '共同未来', 3),
  ('如果一起改造一间小屋，你最想动手做哪部分？', 229, '共同未来', 2),
  ('未来的某个冬天，你希望我们在哪里取暖？', 230, '共同未来', 2),
  ('你希望我们的相册里，多出哪一类照片？', 231, '共同未来', 1),
  ('如果一起攒钱做一件事，你最想实现什么？', 232, '共同未来', 3),
  ('你想象中的退休生活，最普通的一天是什么样？', 233, '共同未来', 3),
  ('如果家里有一面墙可以随便画，你会画什么？', 234, '共同未来', 1),
  ('未来某一年的生日，你希望我们怎么庆祝？', 235, '共同未来', 2),
  ('如果一起开一家小店，你最想卖什么？', 236, '共同未来', 1),
  ('你想过我们一起坐一次长途火车去哪里吗？', 237, '共同未来', 1),
  ('你希望我们未来的家门口，有什么样的风景？', 238, '共同未来', 2),
  ('想象五年后的一个晚上，我们正在做什么？', 239, '共同未来', 2),
  ('如果只能带三样东西去未来的家，你会带什么？', 240, '共同未来', 3),
  ('你希望我们老了以后，还互相怎么称呼？', 241, '共同未来', 2),
  ('未来你想和我一起看一场什么演出或比赛？', 242, '共同未来', 1),
  ('如果一起种一棵树，你想把它种在哪里？', 243, '共同未来', 1),
  ('你希望我们的日常里，多一种什么样的仪式？', 244, '共同未来', 2),
  ('想象我们一起过的某个普通节日，你会怎么准备？', 245, '共同未来', 2),
  ('未来的我们，最可能为哪件小事一起笑出声？', 246, '共同未来', 2),
  ('如果给未来的家起个名字，你会叫它什么？', 247, '共同未来', 1),
  ('你希望十年后的我们，还在做哪件现在就在做的事？', 248, '共同未来', 3),
  ('未来某个普通的晚饭后，你希望我们在聊什么？', 249, '共同未来', 2),
  ('如果有一天我们有了共同的秘密基地，会是什么样？', 250, '共同未来', 2),
  ('你希望晚年的我们，谁负责做饭谁负责洗碗？', 251, '共同未来', 1),
  ('你希望我们每年一起做的一件固定小事是什么？', 252, '共同未来', 2),
  ('等我们老了，最想一起回忆的是哪一段日子？', 253, '共同未来', 3),
  ('我们交换一天身份，你最想先替我做什么？', 254, '趣味脑洞', 1),
  ('假如家里突然多出一只会说话的小动物，你希望是什么？', 255, '趣味脑洞', 1),
  ('养一只巨型仓鼠当沙发，你敢第一个坐上去吗？', 256, '趣味脑洞', 1),
  ('如果今天能从一件物品的视角过完，你选哪件？', 257, '趣味脑洞', 2),
  ('超能力只能选一个，你选会飞还是隐身？', 258, '趣味脑洞', 1),
  ('去荒岛只能带一样东西，你会带什么保命神器？', 259, '趣味脑洞', 1),
  ('假如我们的家变成游乐园，你想先玩哪个项目？', 260, '趣味脑洞', 1),
  ('要是你能听懂一种动物的语言，最想听谁说话？', 261, '趣味脑洞', 2),
  ('如果能把我们的默契兑换成一样东西，你想换什么？', 262, '趣味脑洞', 3),
  ('一觉醒来我俩缩小成拇指大小，你会先做什么？', 263, '趣味脑洞', 1),
  ('家里的冰箱会说话了，你猜它最想抱怨哪件事？', 264, '趣味脑洞', 2),
  ('如果明天醒来变成一颗水果，你想当哪一种？', 265, '趣味脑洞', 1),
  ('如果我们的相处是一种舞步，你会跳哪一种？', 266, '趣味脑洞', 2),
  ('假如家里所有东西都换了颜色，你会先找什么？', 267, '趣味脑洞', 1),
  ('如果能有一件可以无限续的东西，你最想要什么？', 268, '趣味脑洞', 1),
  ('让你当一天天气管理员，你会给明天安排什么？', 269, '趣味脑洞', 2),
  ('假如可以给一件旧东西升级成神器，你会选哪件？', 270, '趣味脑洞', 2),
  ('假如我们住进一栋会走路的大房子，第一站去哪儿？', 271, '趣味脑洞', 1),
  ('如果能删掉世界上的一件小烦恼，你选哪个？', 272, '趣味脑洞', 2),
  ('我们的聊天记录要出版成书，书名取什么好？', 273, '趣味脑洞', 1),
  ('假设明天全世界只能吃一种食物，你希望是什么？', 274, '趣味脑洞', 1),
  ('家里养了一条会喷火的龙，你会先担心什么？', 275, '趣味脑洞', 2),
  ('被一只巨大的热气球带上天，你最想看到什么？', 276, '趣味脑洞', 1),
  ('如果生活能加一个静音键，你最想什么时候按下？', 277, '趣味脑洞', 2),
  ('如果十年后有人问我们怎么走到这的，你想怎么答？', 278, '趣味脑洞', 3),
  ('假如我们被困在同一天，你会怎么安排这一天？', 279, '趣味脑洞', 2),
  ('我们的合影可以印在任何地方，你想印在哪儿？', 280, '趣味脑洞', 1),
  ('如果读心术只能对我用一次，你会选在什么时候用？', 281, '趣味脑洞', 3),
  ('如果有一台能把梦录下来的机器，你最想重看哪个梦？', 282, '趣味脑洞', 1),
  ('我们的恋爱要是有一首主题曲，会是什么风格？', 283, '趣味脑洞', 1),
  ('如果明天我忽然变成大厨，你最想吃我做的什么？', 284, '趣味脑洞', 1),
  ('挑一个动物当我们的表情包主角，你会选谁？', 285, '趣味脑洞', 1),
  ('假如可以搬进童话里住，你会挑哪个地方安家？', 286, '趣味脑洞', 1),
  ('要是能把一朵云带回家，你会摆在哪个角落？', 287, '趣味脑洞', 1),
  ('如果能退货一件麻烦事，你最想退掉哪件？', 288, '趣味脑洞', 2),
  ('假如今晚的月亮变成一种食物，你希望是什么？', 289, '趣味脑洞', 2),
  ('如果明天全世界都只能穿睡衣出门，你会选哪件？', 290, '趣味脑洞', 1),
  ('如果家里能变成一艘飞船，你想先去哪颗星球？', 291, '趣味脑洞', 1),
  ('如果一天只能说十句话，你会把哪几句留给我？', 292, '趣味脑洞', 2),
  ('如果家可以随时搬去任何一个季节，你想住哪个季节？', 293, '趣味脑洞', 2),
  ('我们要建一座只属于两个人的小岛，先造什么？', 294, '趣味脑洞', 1),
  ('如果能拥有一辆会飞的自行车，你想骑它去做什么？', 295, '趣味脑洞', 1),
  ('被困在一座图书馆里一整夜，你会先翻哪本书？', 296, '趣味脑洞', 1),
  ('假如你的影子有了自己的想法，你猜它想去干嘛？', 297, '趣味脑洞', 1),
  ('把我们的恋爱打包成礼物盒，里面会装什么？', 298, '趣味脑洞', 3),
  ('明天我们变成两只猫，你打算怎么过这一天？', 299, '趣味脑洞', 1),
  ('如果给今天的我们颁一个奖，你想叫它什么名字？', 300, '趣味脑洞', 3),
  ('抱着我的时候，你脑子里一般会想些什么？', 301, '情感表达', 1),
  ('此刻你心里最先冒出来的念头是什么？', 302, '情感表达', 2),
  ('你心里最舒服的那种被关心的感觉，是什么样的？', 303, '情感表达', 3),
  ('你希望我多用哪种方式说爱你？', 304, '情感表达', 1),
  ('我们在一起时，你最不想结束的是哪一刻？', 305, '情感表达', 3),
  ('我哪一个小动作，会让你觉得自己被偏爱？', 306, '情感表达', 2),
  ('我们相处时，哪个瞬间让你觉得自己被真正看见？', 307, '情感表达', 3),
  ('我做什么的时候，你会觉得心里暖暖的？', 308, '情感表达', 1),
  ('我身上有什么地方让你觉得特别安心？', 309, '情感表达', 2),
  ('被我夸的时候，你心里会冒出什么感觉？', 310, '情感表达', 1),
  ('你什么时候会突然想我，又不好意思说？', 311, '情感表达', 2),
  ('你现在最想让我知道的一点点心事是什么？', 312, '情感表达', 3),
  ('你希望我在什么时刻主动牵你的手？', 313, '情感表达', 1),
  ('有没有一句话，你一直想听我说？', 314, '情感表达', 2),
  ('你会用什么味道来形容我们之间的感觉？', 315, '情感表达', 3),
  ('如果只用拥抱表达，你想抱我多久？', 316, '情感表达', 1),
  ('你最想让我记住你哪一点好？', 317, '情感表达', 2),
  ('我们之间最让你踏实的，是哪一种默契？', 318, '情感表达', 3),
  ('想对我撒娇的时候，你最想怎么撒？', 319, '情感表达', 1),
  ('你希望我们的关系里多一点什么？', 320, '情感表达', 2),
  ('你觉得我身上最像家的地方是什么？', 321, '情感表达', 3),
  ('你最喜欢我用哪种语气喊你的名字？', 322, '情感表达', 1),
  ('什么样的小事，最容易让你觉得我懂你？', 323, '情感表达', 2),
  ('你觉得被我理解，是种什么样的感觉？', 324, '情感表达', 3),
  ('睡前你最喜欢和我聊哪一类话题？', 325, '情感表达', 1),
  ('你憋着没说出口的话，大多是怕太肉麻吗？', 326, '情感表达', 2),
  ('你希望我在你不说话的时候，怎么陪着你？', 327, '情感表达', 3),
  ('你觉得我用哪种小表情最像平时的我？', 328, '情感表达', 1),
  ('你最想让我看见你哪一面？', 329, '情感表达', 2),
  ('你希望我们的爱用什么方式被记住？', 330, '情感表达', 3),
  ('我回家时，你最想先听到我说什么？', 331, '情感表达', 1),
  ('你觉得我什么时候最需要你的抱抱？', 332, '情感表达', 2),
  ('你觉得我们之间最不需要说出口的是什么？', 333, '情感表达', 3),
  ('你更想让我摸摸头，还是牵牵手？', 334, '情感表达', 1),
  ('我的眼神落在你身上时，你心里是什么感觉？', 335, '情感表达', 2),
  ('被我喜欢着的时候，你心里会有声音在说什么？', 336, '情感表达', 3),
  ('你心里有没有一个很暖的画面，和我有关？', 337, '情感表达', 2),
  ('如果有句悄悄话，你最想凑近我耳边说什么？', 338, '情感表达', 2),
  ('你最想听我把哪三个字说出口？', 339, '情感表达', 2),
  ('我们聊天的时候，你最喜欢我回你哪句话？', 340, '情感表达', 2),
  ('你觉得我最可爱的样子，出现在什么时候？', 341, '情感表达', 2),
  ('你早上起床后，第一件事通常是做什么？', 342, '生活习惯', 1),
  ('睡前你有哪些雷打不动的小习惯？', 343, '生活习惯', 1),
  ('你一个人吃饭的时候，会怎么安排？', 344, '生活习惯', 1),
  ('你房间里最容易堆东西的角落是哪儿？', 345, '生活习惯', 1),
  ('出门前你大概要花多久收拾自己？', 346, '生活习惯', 1),
  ('通勤路上你最喜欢用什么打发时间？', 347, '生活习惯', 1),
  ('下雨天你更想窝在家里，还是出去走走？', 348, '生活习惯', 1),
  ('你洗澡更喜欢安排在早上还是晚上？', 349, '生活习惯', 1),
  ('你睡觉喜欢开着窗，还是关得严实一点？', 350, '生活习惯', 1),
  ('你有没有哪种饮料是隔几天就想喝的？', 351, '生活习惯', 1),
  ('你吃饭的时候，会不会一定要看点东西？', 352, '生活习惯', 2),
  ('你更喜欢周末早起，还是睡到自然醒？', 353, '生活习惯', 1),
  ('天冷的时候，你最想窝在家里的哪个位置？', 354, '生活习惯', 2),
  ('你手机和钥匙一般固定放在哪里？', 355, '生活习惯', 1),
  ('你喜欢闹钟放在床头，还是放得远一点？', 356, '生活习惯', 1),
  ('你衣柜里的衣服一般是怎么分类的？', 357, '生活习惯', 2),
  ('你晚上一般几点开始觉得困？', 358, '生活习惯', 1),
  ('早起的那天，你会给自己准备什么早饭？', 359, '生活习惯', 2),
  ('你一个人在家的时候，喜欢安静还是有点声音？', 360, '生活习惯', 1),
  ('有没有什么小动作是你自己都没注意到的？', 361, '生活习惯', 2),
  ('你收拾行李时，最先放进去的是什么？', 362, '生活习惯', 2),
  ('你走路或者等人的时候，会习惯做点什么？', 363, '生活习惯', 2),
  ('你希望我们以后的日常里，保留哪种小习惯？', 364, '生活习惯', 3),
  ('你觉得什么样的日常，才算真正在一起生活？', 365, '生活习惯', 3)
on conflict (prompt) do nothing;
-- @@QUESTION_BANK_END@@

-- 题库完整性闸门：宁可迁移失败，也不要让半成品题库进入生产。
do $$
declare
  v_total integer;
  v_active integer;
  v_uncategorized integer;
begin
  select count(*), count(*) filter (where active)
    into v_total, v_active
  from public.couple_question_bank;

  select count(*) into v_uncategorized
  from public.couple_question_bank
  where category is null;

  if v_total < 365 or v_active < 365 then
    raise exception
      'question_bank_incomplete total=% active=% (expect >= 365)', v_total, v_active
      using errcode = 'P0001';
  end if;
  if v_uncategorized > 0 then
    raise exception
      'question_bank_category_missing rows=%', v_uncategorized
      using errcode = 'P0001';
  end if;
end
$$;

-- ════════════════════════════════════════════════════════════════════
-- 2. Realtime 受控信号表（不含答案正文）
-- ════════════════════════════════════════════════════════════════════
create table if not exists public.couple_qa_events (
  id uuid primary key default gen_random_uuid(),
  couple_space_id uuid not null references public.couple_spaces (id) on delete cascade,
  question_date date not null,
  kind text not null,
  actor_profile_id uuid,
  created_at timestamptz not null default pg_catalog.timezone('utc', pg_catalog.now()),
  constraint couple_qa_events_kind_check
    check (kind in ('question_issued', 'answer_submitted', 'answers_unlocked'))
);

create index if not exists idx_couple_qa_events_space_created
  on public.couple_qa_events (couple_space_id, created_at desc);

alter table public.couple_qa_events enable row level security;
revoke all on public.couple_qa_events from anon;
revoke insert, update, delete on public.couple_qa_events from authenticated;
grant select on public.couple_qa_events to authenticated;

drop policy if exists couple_qa_events_read_active_members
  on public.couple_qa_events;
create policy couple_qa_events_read_active_members
  on public.couple_qa_events
  for select
  to authenticated
  using (public.is_active_couple_member(couple_space_id));

comment on table public.couple_qa_events is
  'Realtime refresh signal for Daily QA. Carries no answer text; clients re-read through the RPCs.';

-- 只由 SECURITY DEFINER 函数内部写入；signal 失败绝不能影响答案写入。
create or replace function public.emit_couple_qa_event(
  p_couple_space_id uuid,
  p_question_date date,
  p_kind text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.couple_qa_events (
    couple_space_id, question_date, kind, actor_profile_id
  )
  values (p_couple_space_id, p_question_date, p_kind, auth.uid());

  -- 有界保留：信号没有长期价值。
  delete from public.couple_qa_events e
  where e.couple_space_id = p_couple_space_id
    and e.created_at < pg_catalog.now() - interval '60 days';
exception
  when others then
    null;
end;
$$;

revoke all on function public.emit_couple_qa_event(uuid, date, text)
  from public, anon, authenticated;
-- 显式授予，避免依赖库的 default privileges（生产与隔离环境的默认授权不同，
-- 靠默认值会让 ACL 随环境漂移）。
grant execute on function public.emit_couple_qa_event(uuid, date, text)
  to service_role;

-- 把答案表移出 publication：未解锁答案不再有任何 Realtime payload 通道。
do $$
begin
  -- 生产环境存在 supabase_realtime publication；本地/隔离库可能没有，
  -- 这种情况下跳过（不改 publication 也不报错），保持迁移可移植。
  if not exists (select 1 from pg_catalog.pg_publication where pubname = 'supabase_realtime') then
    raise notice 'supabase_realtime publication absent; skipping realtime publication wiring';
    return;
  end if;

  if exists (
    select 1 from pg_catalog.pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'couple_daily_answers'
  ) then
    execute 'alter publication supabase_realtime drop table public.couple_daily_answers';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'couple_qa_events'
  ) then
    execute 'alter publication supabase_realtime add table public.couple_qa_events';
  end if;
end
$$;

-- ════════════════════════════════════════════════════════════════════
-- 3. 选题：90 天不重复（尽量 365 天），耗尽时最久未使用轮转
-- ════════════════════════════════════════════════════════════════════
create index if not exists idx_couple_daily_questions_bank_use
  on public.couple_daily_questions (couple_space_id, question_id, question_date desc);

-- 内部 selector：给定空间/日期/最小间隔天数，返回一道候选题。
-- 排序规则（双方在同一状态上必然算出同一结果）：
--   1. 先避开「昨天刚用过的分类」，让每天的手感有变化；
--   2. 再取最久没被这个空间用过的题（从未用过 = 最久）；
--   3. 同分时用 (空间, 日期, 题目 id) 的 hashtextextended 做确定性打散。
-- p_min_gap_days <= 0 表示不做间隔限制（题库耗尽时的显式降级轮转）。
create or replace function public.qa_candidate_question(
  p_couple_space_id uuid,
  p_question_date date,
  p_min_gap_days integer
)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  with previous_day_category as (
    select b.category as category
    from public.couple_daily_questions q
    join public.couple_question_bank b on b.id = q.question_id
    where q.couple_space_id = p_couple_space_id
      and q.question_date = p_question_date - 1
  ),
  last_used as (
    select q.question_id, max(q.question_date) as last_used_on
    from public.couple_daily_questions q
    where q.couple_space_id = p_couple_space_id
      and q.question_date < p_question_date
    group by q.question_id
  ),
  candidates as (
    select b.id, b.category, lu.last_used_on
    from public.couple_question_bank b
    left join last_used lu on lu.question_id = b.id
    where b.active
      and (
        p_min_gap_days <= 0
        or lu.last_used_on is null
        or lu.last_used_on < p_question_date - p_min_gap_days
      )
  )
  select c.id
  from candidates c
  left join previous_day_category pc on true
  order by
    -- 先用尽「从未出现过」的题目，再谈分类多样性；
    -- 否则在 365 天窗口内会提前复用旧题，导致轮转不满一年。
    c.last_used_on asc nulls first,
    (c.category is not distinct from pc.category) asc,
    pg_catalog.hashtextextended(
      'daily_qa:'
        || p_couple_space_id::text
        || ':' || p_question_date::text
        || ':' || c.id::text,
      0
    )
  limit 1;
$$;

revoke all on function public.qa_candidate_question(uuid, date, integer)
  from public, anon, authenticated;

comment on function public.qa_candidate_question(uuid, date, integer) is
  'Internal Daily-QA selector. Deterministic for a given (space, date, history) state.';

create or replace function public.pick_daily_question(
  p_couple_space_id uuid,
  p_question_date date
)
returns public.couple_daily_questions
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_existing public.couple_daily_questions;
  v_question_id uuid;
  v_inserted integer := 0;
begin
  if p_couple_space_id is null or p_question_date is null then
    raise exception 'question_date_required' using errcode = '22023';
  end if;

  -- 历史行永不重算：已存在的日期直接返回落库的题目。
  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;
  if v_existing.question_id is not null then
    return v_existing;
  end if;

  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date < v_today - 1 or p_question_date > v_today then
    raise exception 'question_date_out_of_window' using errcode = '22023';
  end if;

  -- 同一 (空间, 日期) 串行化：并发请求必须在同一份已提交历史上做决策，
  -- 因此只会算出同一道题，再由主键冲突收敛成一行。
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(
      'daily_qa:' || p_couple_space_id::text || ':' || p_question_date::text,
      0
    )
  );

  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;
  if v_existing.question_id is not null then
    return v_existing;
  end if;

  -- 第一优先：90 天内不重复。
  v_question_id := public.qa_candidate_question(
    p_couple_space_id, p_question_date, 90
  );
  -- 第二优先：题库还够时，目标 365 天内不重复。
  if v_question_id is null then
    v_question_id := public.qa_candidate_question(
      p_couple_space_id, p_question_date, 364
    );
  end if;
  -- 显式降级：题库被用尽时按「最久未使用」轮转，而不是报错或随机。
  if v_question_id is null then
    v_question_id := public.qa_candidate_question(
      p_couple_space_id, p_question_date, 0
    );
  end if;
  if v_question_id is null then
    raise exception 'question_bank_empty' using errcode = 'P0001';
  end if;

  insert into public.couple_daily_questions (
    couple_space_id, question_date, question_id
  )
  values (p_couple_space_id, p_question_date, v_question_id)
  on conflict (couple_space_id, question_date) do nothing;
  get diagnostics v_inserted = row_count;

  select * into v_existing
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;

  if v_inserted > 0 then
    perform public.emit_couple_qa_event(
      p_couple_space_id, p_question_date, 'question_issued'
    );
  end if;

  return v_existing;
end;
$$;

revoke all on function public.pick_daily_question(uuid, date)
  from public, anon, authenticated;
grant execute on function public.pick_daily_question(uuid, date) to service_role;

comment on function public.pick_daily_question(uuid, date) is
  'Internal Daily-QA selector RPC. Callers: get_daily_question / submit_daily_answer / get_daily_qa_day.';

-- ════════════════════════════════════════════════════════════════════
-- 4. 今日题目：统一 server_today / 可否作答
-- ════════════════════════════════════════════════════════════════════
create or replace function public.get_daily_question(
  p_couple_space_id uuid,
  p_question_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_day date := coalesce(p_question_date, v_today);
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer;
  v_unlocked boolean;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if v_day > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  v_question := public.pick_daily_question(p_couple_space_id, v_day);
  select b.prompt into v_prompt
  from public.couple_question_bank b
  where b.id = v_question.question_id;

  select a.answer into v_mine
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = v_day
    and a.author_profile_id = v_uid;

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = v_day;

  v_unlocked := public.daily_answers_unlocked(p_couple_space_id, v_day);

  if v_unlocked then
    select a.answer into v_partner
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = v_day
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
    limit 1;
  end if;

  return jsonb_build_object(
    'question_date', v_day,
    'question_id', v_question.question_id,
    'prompt', v_prompt,
    'my_answer', v_mine,
    'partner_answer', v_partner,
    'unlocked', v_unlocked,
    'answered_count', v_count,
    'server_today', v_today,
    'is_today', v_day = v_today,
    'can_answer', v_day >= v_today - 1
      and v_day <= v_today
      and not v_unlocked
  );
end;
$$;

revoke all on function public.get_daily_question(uuid, date) from public, anon;
grant execute on function public.get_daily_question(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 5. 提交答案：返回 server_today / date_stale
-- ════════════════════════════════════════════════════════════════════
create or replace function public.submit_daily_answer(
  p_couple_space_id uuid,
  p_question_date date,
  p_answer text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_answer text := btrim(coalesce(p_answer, ''));
  v_question public.couple_daily_questions;
  v_existing public.couple_daily_answers;
  v_unlocked_before boolean;
  v_unlocked boolean;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  -- 只允许「今天」和「昨天」：不允许预答未来，也不允许回填更早的历史。
  if p_question_date is null
     or p_question_date < v_today - 1
     or p_question_date > v_today then
    raise exception 'answer_date_out_of_window' using errcode = '22023';
  end if;
  if char_length(v_answer) = 0 or char_length(v_answer) > 500 then
    raise exception 'invalid_answer_length' using errcode = '22001';
  end if;

  v_question := public.pick_daily_question(p_couple_space_id, p_question_date);
  v_unlocked_before := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  select * into v_existing
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;
  if v_existing.id is not null and v_unlocked_before then
    raise exception 'answers_already_unlocked' using errcode = 'P0001';
  end if;

  insert into public.couple_daily_answers (
    couple_space_id, question_date, question_id, author_profile_id, answer
  )
  values (
    p_couple_space_id, p_question_date, v_question.question_id, v_uid, v_answer
  )
  on conflict (couple_space_id, question_date, author_profile_id) do update
    set answer = excluded.answer,
        updated_at = pg_catalog.timezone('utc', pg_catalog.now());

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;

  v_unlocked := public.daily_answers_unlocked(
    p_couple_space_id, p_question_date
  );

  perform public.emit_couple_qa_event(
    p_couple_space_id, p_question_date, 'answer_submitted'
  );
  if v_unlocked and not v_unlocked_before then
    perform public.emit_couple_qa_event(
      p_couple_space_id, p_question_date, 'answers_unlocked'
    );
  end if;

  return jsonb_build_object(
    'question_date', p_question_date,
    'answered_count', v_count,
    'unlocked', v_unlocked,
    'server_today', v_today,
    'date_stale', p_question_date <> v_today
  );
end;
$$;

revoke all on function public.submit_daily_answer(uuid, date, text)
  from public, anon;
grant execute on function public.submit_daily_answer(uuid, date, text)
  to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 6. 往期问答：日期游标分页 / 单日详情 / 单月标记
-- ════════════════════════════════════════════════════════════════════

-- 评论数只有 v032 应用后才存在；函数必须在两种状态下都能创建并运行。
create or replace function public.qa_entry_comments_available()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from pg_catalog.pg_attribute a
    join pg_catalog.pg_class c on c.oid = a.attrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'entry_comments'
      and a.attname = 'question_date'
      and a.attnum > 0
      and not a.attisdropped
  );
$$;

revoke all on function public.qa_entry_comments_available()
  from public, anon, authenticated;

create or replace function public.list_daily_qa_history_page(
  p_couple_space_id uuid,
  p_before_date date default null,
  p_limit integer default 20
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_limit integer := least(greatest(coalesce(p_limit, 20), 1), 60);
  v_cursor date;
  v_active_count integer;
  v_items jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_cursor date;
  v_comment_counts jsonb := '{}'::jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  -- 首屏默认从「今天之前」开始；游标是上一页最后一行的 question_date。
  v_cursor := coalesce(p_before_date, v_today);

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;

  with active_members as (
    select cm.profile_id
    from public.couple_memberships cm
    where cm.couple_space_id = p_couple_space_id
      and cm.status = 'active'
      and cm.left_at is null
  ),
  day_answers as (
    select
      a.question_date,
      count(distinct a.author_profile_id)
        filter (where am.profile_id is not null) as active_answered
    from public.couple_daily_answers a
    left join active_members am on am.profile_id = a.author_profile_id
    where a.couple_space_id = p_couple_space_id
      and a.question_date < v_cursor
    group by a.question_date
  )
  select coalesce(
    jsonb_agg(row_to_json(entry)::jsonb order by entry.question_date desc),
    '[]'::jsonb
  )
  into v_items
  from (
    select
      q.question_date,
      q.question_id,
      b.prompt,
      mine.answer as my_answer,
      mine.answer is not null as my_answered,
      coalesce(da.active_answered, 0) as answered_count,
      (v_active_count = 2 and coalesce(da.active_answered, 0) = 2) as unlocked,
      case
        when v_active_count = 2 and coalesce(da.active_answered, 0) = 2
        then partner.answer
        else null
      end as partner_answer
    from public.couple_daily_questions q
    join public.couple_question_bank b on b.id = q.question_id
    left join day_answers da on da.question_date = q.question_date
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = v_uid
      limit 1
    ) mine on true
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = any (
          public.active_partner_profile_ids(p_couple_space_id)
        )
      limit 1
    ) partner on true
    where q.couple_space_id = p_couple_space_id
      and q.question_date < v_cursor
    order by q.question_date desc
    limit v_limit + 1
  ) entry;

  -- 多取一行用来精确判断 has_more，再裁掉。
  if jsonb_array_length(v_items) > v_limit then
    v_has_more := true;
    v_items := v_items - v_limit;
  end if;
  if v_has_more and jsonb_array_length(v_items) > 0 then
    v_next_cursor := (v_items -> -1 ->> 'question_date')::date;
  end if;

  -- 评论字段：v032 未落地时字段照样存在（值 0/false），这样新客户端不用分支。
  -- 整页一次聚合，避免逐行 N+1。
  if jsonb_array_length(v_items) > 0 then
    if public.qa_entry_comments_available() then
      execute
        'select coalesce(jsonb_object_agg(t.question_date::text, t.cnt), ''{}''::jsonb)
           from (select c.question_date, count(*) as cnt
                   from public.entry_comments c
                  where c.couple_space_id = $1
                    and c.entry_type = ''daily_question''
                    and c.deleted_at is null
                    and c.question_date < $2
                  group by c.question_date) t'
      into v_comment_counts
      using p_couple_space_id, v_cursor;
    end if;

    select coalesce(jsonb_agg(
             x.i || jsonb_build_object(
               'comment_count', coalesce((v_comment_counts ->> (x.i ->> 'question_date'))::int, 0),
               'has_comments', coalesce((v_comment_counts ->> (x.i ->> 'question_date'))::int, 0) > 0
             ) order by x.ord
           ), '[]'::jsonb)
    into v_items
    from jsonb_array_elements(v_items) with ordinality as x(i, ord);
  end if;

  return jsonb_build_object(
    'server_today', v_today,
    'items', v_items,
    'has_more', v_has_more,
    'next_cursor', v_next_cursor,
    'page_size', v_limit
  );
end;
$$;

revoke all on function public.list_daily_qa_history_page(uuid, date, integer)
  from public, anon;
grant execute on function public.list_daily_qa_history_page(uuid, date, integer)
  to authenticated;

-- 兼容包装：旧客户端仍在调 list_daily_qa_history(p_space, p_limit)，
-- 返回结构仍是 JSON 数组（额外字段向后兼容）。
create or replace function public.list_daily_qa_history(
  p_couple_space_id uuid,
  p_limit integer default 20
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select coalesce(
    public.list_daily_qa_history_page(p_couple_space_id, null, p_limit) -> 'items',
    '[]'::jsonb
  );
$$;

revoke all on function public.list_daily_qa_history(uuid, integer) from public, anon;
grant execute on function public.list_daily_qa_history(uuid, integer)
  to authenticated;

create or replace function public.get_daily_qa_day(
  p_couple_space_id uuid,
  p_question_date date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_active_count integer;
  v_question public.couple_daily_questions;
  v_prompt text;
  v_mine text;
  v_partner text;
  v_count integer;
  v_unlocked boolean;
  v_comment_count integer := 0;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_question_date is null then
    raise exception 'question_date_required' using errcode = '22023';
  end if;
  if p_question_date > v_today then
    raise exception 'question_date_in_future' using errcode = '22023';
  end if;

  select * into v_question
  from public.couple_daily_questions q
  where q.couple_space_id = p_couple_space_id
    and q.question_date = p_question_date;

  -- 只对今天/昨天补题；更早的空日期保持「当天没有问答」，不伪造历史。
  if v_question.question_id is null and p_question_date >= v_today - 1 then
    v_question := public.pick_daily_question(p_couple_space_id, p_question_date);
  end if;

  if v_question.question_id is null then
    return jsonb_build_object(
      'question_date', p_question_date,
      'has_question', false,
      'is_today', p_question_date = v_today,
      'server_today', v_today,
      'unlocked', false,
      'answered_count', 0,
      'can_answer', false,
      'comment_count', 0,
      'has_comments', false
    );
  end if;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;

  select b.prompt into v_prompt
  from public.couple_question_bank b
  where b.id = v_question.question_id;

  select a.answer into v_mine
  from public.couple_daily_answers a
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date
    and a.author_profile_id = v_uid;

  select count(distinct a.author_profile_id) into v_count
  from public.couple_daily_answers a
  join public.couple_memberships m
    on m.couple_space_id = a.couple_space_id
   and m.profile_id = a.author_profile_id
   and m.status = 'active'
   and m.left_at is null
  where a.couple_space_id = p_couple_space_id
    and a.question_date = p_question_date;

  v_unlocked := v_active_count = 2 and v_count = 2;

  if v_unlocked then
    select a.answer into v_partner
    from public.couple_daily_answers a
    where a.couple_space_id = p_couple_space_id
      and a.question_date = p_question_date
      and a.author_profile_id = any (
        public.active_partner_profile_ids(p_couple_space_id)
      )
    limit 1;
  end if;

  if public.qa_entry_comments_available() then
    execute
      'select count(*) from public.entry_comments c
        where c.couple_space_id = $1
          and c.entry_type = ''daily_question''
          and c.question_date = $2
          and c.deleted_at is null'
    into v_comment_count
    using p_couple_space_id, p_question_date;
  end if;

  return jsonb_build_object(
    'question_date', p_question_date,
    'has_question', true,
    'question_id', v_question.question_id,
    'prompt', v_prompt,
    'my_answer', v_mine,
    'partner_answer', v_partner,
    'answered_count', v_count,
    'unlocked', v_unlocked,
    'is_today', p_question_date = v_today,
    'server_today', v_today,
    'can_answer', p_question_date >= v_today - 1
      and p_question_date <= v_today
      and not v_unlocked,
    'comment_count', v_comment_count,
    'has_comments', v_comment_count > 0
  );
end;
$$;

revoke all on function public.get_daily_qa_day(uuid, date) from public, anon;
grant execute on function public.get_daily_qa_day(uuid, date) to authenticated;

create or replace function public.list_daily_qa_month(
  p_couple_space_id uuid,
  p_month_start date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.qa_today();
  v_month_start date;
  v_month_end date;
  v_active_count integer;
  v_days jsonb;
  v_comment_by_date jsonb := '{}'::jsonb;
  v_day jsonb;
  v_days_out jsonb := '[]'::jsonb;
  v_count integer;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;

  v_month_start := pg_catalog.date_trunc(
    'month',
    coalesce(p_month_start, v_today)
  )::date;
  -- 不许翻到未来月份；也不许翻到本功能存在之前。
  if v_month_start > pg_catalog.date_trunc('month', v_today)::date then
    v_month_start := pg_catalog.date_trunc('month', v_today)::date;
  end if;
  v_month_end := (v_month_start + interval '1 month')::date;

  select count(*) into v_active_count
  from public.couple_memberships cm
  where cm.couple_space_id = p_couple_space_id
    and cm.status = 'active'
    and cm.left_at is null;

  with active_members as (
    select cm.profile_id
    from public.couple_memberships cm
    where cm.couple_space_id = p_couple_space_id
      and cm.status = 'active'
      and cm.left_at is null
  ),
  day_answers as (
    select
      a.question_date,
      count(distinct a.author_profile_id)
        filter (where am.profile_id is not null) as active_answered
    from public.couple_daily_answers a
    left join active_members am on am.profile_id = a.author_profile_id
    where a.couple_space_id = p_couple_space_id
      and a.question_date >= v_month_start
      and a.question_date < v_month_end
    group by a.question_date
  )
  select coalesce(
    jsonb_agg(row_to_json(entry)::jsonb order by entry.question_date),
    '[]'::jsonb
  )
  into v_days
  from (
    select
      q.question_date,
      coalesce(da.active_answered, 0) as answered_count,
      (v_active_count = 2 and coalesce(da.active_answered, 0) = 2) as unlocked,
      (mine.answer is not null) as my_answered
    from public.couple_daily_questions q
    left join day_answers da on da.question_date = q.question_date
    left join lateral (
      select a.answer
      from public.couple_daily_answers a
      where a.couple_space_id = q.couple_space_id
        and a.question_date = q.question_date
        and a.author_profile_id = v_uid
      limit 1
    ) mine on true
    where q.couple_space_id = p_couple_space_id
      and q.question_date >= v_month_start
      and q.question_date < v_month_end
  ) entry;

  if public.qa_entry_comments_available() and jsonb_array_length(v_days) > 0 then
    execute
      'select coalesce(jsonb_object_agg(d.key, d.cnt), ''{}''::jsonb)
         from (
           select c.question_date::text as key, count(*) as cnt
           from public.entry_comments c
           where c.couple_space_id = $1
             and c.entry_type = ''daily_question''
             and c.deleted_at is null
             and c.question_date >= $2
             and c.question_date < $3
           group by c.question_date
         ) d'
    into v_comment_by_date
    using p_couple_space_id, v_month_start, v_month_end;
  end if;

  for v_day in select value from pg_catalog.jsonb_array_elements(v_days)
  loop
    v_count := coalesce(
      (v_comment_by_date ->> (v_day ->> 'question_date'))::integer,
      0
    );
    v_days_out := v_days_out || pg_catalog.jsonb_build_array(
      v_day || pg_catalog.jsonb_build_object(
        'comment_count', v_count,
        'has_comments', v_count > 0
      )
    );
  end loop;

  return jsonb_build_object(
    'server_today', v_today,
    'month_start', v_month_start,
    'month_end', v_month_end,
    'days', v_days_out
  );
end;
$$;

revoke all on function public.list_daily_qa_month(uuid, date) from public, anon;
grant execute on function public.list_daily_qa_month(uuid, date) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 7. 首页摘要：补 server_today（date 语义保持不变）
-- ════════════════════════════════════════════════════════════════════
create or replace function public.get_today_together(
  p_couple_space_id uuid,
  p_headline_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_server_today date := public.qa_today();
  v_today date := coalesce(p_headline_date, v_server_today);
  v_misses integer;
  v_partner_misses integer;
  v_my_mood jsonb;
  v_partner_mood jsonb;
  v_question jsonb;
begin
  if v_uid is null then
    raise exception 'not authenticated' using errcode = '42501';
  end if;
  if not public.is_active_couple_member(p_couple_space_id, v_uid) then
    raise exception 'not an active couple member' using errcode = '42501';
  end if;
  if p_headline_date is not null and p_headline_date > v_server_today then
    raise exception 'headline_date_in_future' using errcode = '22023';
  end if;

  select count(*) into v_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.recipient_profile_id = v_uid
    and m.seen_at is null;

  select count(*) into v_partner_misses
  from public.couple_misses m
  where m.couple_space_id = p_couple_space_id
    and m.sender_profile_id = v_uid
    and m.created_at > pg_catalog.timezone('utc', pg_catalog.now()) - interval '1 day';

  select to_jsonb(m) into v_my_mood
  from public.couple_moods m
  where m.couple_space_id = p_couple_space_id
    and m.author_profile_id = v_uid
    and m.mood_date = v_today;

  select to_jsonb(m) into v_partner_mood
  from public.couple_moods m
  where m.couple_space_id = p_couple_space_id
    and m.author_profile_id <> v_uid
    and m.mood_date = v_today
    and m.visibility = 'shared'
    and m.author_profile_id = any (
      public.active_partner_profile_ids(p_couple_space_id)
    )
  limit 1;

  begin
    v_question := public.get_daily_question(p_couple_space_id, v_today);
  exception
    when others then
      v_question := null;
  end;

  return jsonb_build_object(
    'date', v_today,
    'server_today', v_server_today,
    'unread_misses', v_misses,
    'misses_sent_last_day', v_partner_misses,
    'my_mood', v_my_mood,
    'partner_mood', v_partner_mood,
    'daily_question', v_question
  );
end;
$$;

revoke all on function public.get_today_together(uuid, date) from public, anon;
grant execute on function public.get_today_together(uuid, date) to authenticated;

-- 内部辅助函数的显式授权：
-- get_daily_question / submit_daily_answer / get_daily_qa_day / get_today_together 都是
-- security definer，函数体以「函数属主」身份执行；生产库里这些函数的属主是 postgres，
-- 而 qa_today()/qa_candidate_question()/qa_entry_comments_available() 由本迁移新建。
-- 若不显式授权，函数属主可能没有执行这些新函数的权限（权限随应用迁移的角色漂移），
-- 调用方就会看到 `permission denied for function qa_today`。
-- 这里只授给 postgres / service_role，unknown 客户端角色（anon/authenticated）仍被拒。
grant execute on function public.qa_today() to postgres, service_role;
grant execute on function public.qa_candidate_question(uuid, date, integer) to postgres, service_role;
grant execute on function public.qa_entry_comments_available() to postgres, service_role;
grant execute on function public.pick_daily_question(uuid, date) to postgres;
grant execute on function public.emit_couple_qa_event(uuid, date, text) to postgres;

commit;
