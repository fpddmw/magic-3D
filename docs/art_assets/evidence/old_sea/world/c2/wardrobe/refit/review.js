"use strict";

const films = [
  ["breeze", "穿过横风", 60, 1150,
    "全身和肩后同时看。快跑时看迎风的前襟，收步时看肩后的发尾与开袖各自落向哪里。",
    [[0,"起步"], [280,"风向改变"], [540,"快跑"], [788,"急停"], [865,"回身"]]],
  ["wind", "站着等风来", 60, 720,
    "保持 05 待机。先来一阵局部风，再转为持续风、反风和静风。看同一阵风经过发丝、披肩和袖缘的时间差。",
    [[42,"局部风"], [245,"持续风"], [332,"反向"], [423,"撤风"], [500,"另一侧"]]],
  ["walk", "走、跑与停步", 60, 1004,
    "空气静止。抬膝只推开碰到的布，留意另一侧和脚后的摆边。镜头跟随转向，三面同步。",
    [[72,"提杖"], [256,"慢跑"], [406,"快跑"], [548,"减速转向"], [846,"停步"]]],
  ["turns", "临时折返", 60, 1230,
    "撤步、急转、停下再提杖。风朝世界中的固定方向吹来，回身会换掉迎风的一侧。",
    [[28,"撤步"], [360,"回转"], [531,"收步"], [781,"急停"], [845,"反风"]]],
  ["long", "连续四十五秒", 60, 2700,
    "斜前和背后全身，整段不重新放置。第二次快跑后看腰间斜披是否会被卷进外层，最后看撤风后落稳的轮廓。",
    [[281,"变向"], [843,"撤步"], [1441,"再跑"], [2001,"减速"], [2357,"反风"]]],
  ["compare", "前版与本次", 30, 2008,
    "左侧为此前的 Fit05，右侧为 Refit21。同一段动作依次换四个视角，每段 502 帧。先看裙摆，再看发尾和开袖。",
    [[0,"侧面全身"], [502,"肩后"], [1004,"斜披"], [1506,"袖口"]]],
  ["clay", "撤去外层", 60, 1004,
    "左侧卸下十一片外层自由布，保留内层、头发和杖。中、右为整装。卸下的部分也退出接触计算。",
    [[104,"起步"], [406,"快跑"], [548,"出弯前"], [846,"收步"]]],
  ["layers", "逐片辨认", 60, 1004,
    "同一段走跑按布片分色。看叠襟、交错的褶尖和低处的开口，短时透色的帧也保留。",
    [[104,"跨步"], [406,"快跑"], [540,"抬膝"], [618,"出弯"], [846,"收步"]]],
  ["air", "关掉空气", 60, 1004,
    "左侧关掉空气，重力、接触和惯性仍在。右侧保留静止空气，人体移动就会产生相对来流。",
    [[104,"走"], [256,"慢跑"], [406,"快跑"], [548,"转向"], [846,"停"]]],
  ["orbit", "静风转台", 60, 600,
    "同一时刻的全身与肩部。相机转过一周，人物保持普通待机，现场没有附加风。",
    [[0,"正面"], [150,"侧面"], [300,"背后"], [450,"另一侧"]]]
];

const plates = [
  ["refit", "同一机位的两次试穿", "看前膝、后摆和收步后的弧线。"],
  ["idle-wind", "不迈步，单独改风", "固定待机与相位，只改风。"],
  ["layers", "卸下、隐藏、整装", "中排隐藏外层后，接触还在。"],
  ["light", "换光与撤饰", "同一帧看肩前和背后。"],
  ["finish", "肩扣与开袖", "近看扣座、织面和卷口。"],
  ["curls", "发束的层次", "从主束看到可独立运动的散丝。"],
  ["early", "第一轮试身", "观察初穿到运动的轮廓变化。"],
  ["R07-wind", "初次拆开卷束", "同一阵风下看 R05 与 R07 的差别。"],
  ["assembly", "装配演进", "对照不同挂法与层间的空间。"],
  ["slip", "布层相遇", "检查收束与错开。"],
  ["R14-transfer", "从受力面回装细节", "对照同一运动中的膝侧和后摆。"],
  ["press", "压在一起的细褶", "同一批受力点，细褶保留多少高度。"],
  ["recovery", "连续急转", "转身后回看背披与腰。"],
  ["unwind", "减速以后", "同一段 45 秒输入，最后一列是停稳时。"],
  ["pass", "杖身与后摆", "看细杆横扫时布边怎样滑过。"],
  ["bench", "在 Blender 里编辑", "同一工作台中的试穿资料。"],
  ["axes", "检查支撑", "看受力面和显示面的位置。"],
  ["limits", "保留的弱处", "这几处值得放慢再看。"]
];

const one = sel => document.querySelector(sel);
const player = one("video");
const chapters = one("#chapters");
let current = 0;
let speed = 1;

function clock(seconds) {
  const pad = n => String(n).padStart(2, "0");
  return pad(Math.floor(seconds / 60)) + "∶" + pad(Math.floor(seconds % 60));
}

function element(tag, label) {
  const el = document.createElement(tag);
  if (label) el.textContent = label;
  return el;
}

function applySpeed(rate) {
  player.defaultPlaybackRate = player.playbackRate = speed = rate;
  for (const item of document.querySelectorAll("#rates button"))
    item.setAttribute("aria-pressed", String(Number(item.dataset.rate) === rate));
}

function showPosition() {
  const fps = films[current][2];
  const frame = Math.min(films[current][3] - 1, Math.floor(player.currentTime * fps + 0.0001));
  const counter = one("#counter");
  counter.textContent = player.currentTime.toFixed(2) + " s";
  counter.title = "第 " + frame + " 帧（从零计）";
}

function seek(frame, play) {
  const [,,fps, count] = films[current];
  const time = Math.min(Math.max(0, frame), count - 1) / fps;
  player.currentTime = time + 0.05 / fps;
  if (play) player.play().catch(() => {});
  showPosition();
}

function step(offset) {
  player.pause();
  const frame = Math.min(films[current][3] - 1, Math.floor(player.currentTime * films[current][2] + 0.0001));
  seek(frame + offset, false);
}

function select(index, play = false) {
  const [id, name, fps,, description, marks] = films[index];
  if (current !== index) {
    player.pause();
    player.removeAttribute("poster");
    player.src = id + ".mp4";
    current = index;
    applySpeed(speed);
  }
  player.setAttribute("aria-label", name + "。" + description);
  one("#label").textContent = name;
  one("#desc").textContent = description;
  one("#source").href = id + ".mp4";
  Array.from(one("#reels").children).forEach((el, i) =>
    el.setAttribute("aria-pressed", String(index === i)));
  chapters.replaceChildren();
  for (const [frame, caption] of marks) {
    const button = element("button");
    button.append(element("span", clock(frame / fps)), caption);
    button.title = (frame / fps).toFixed(2) + " 秒";
    button.addEventListener("click", () => seek(frame, true));
    chapters.append(button);
  }
  if (play) {
    if (player.ended) player.currentTime = 0;
    player.play().catch(() => {});
  }
}

films.forEach((film, i) => {
  const button = element("button");
  const duration = element("time", clock(Math.round(film[3] / film[2])));
  duration.dateTime = "PT" + (film[3] / film[2]).toFixed(3) + "S";
  button.append(element("span", String(i+1).padStart(2, "0")), film[1], duration);
  button.addEventListener("click", () => select(i, true));
  one("#reels").append(button);
});
for (const item of document.querySelectorAll("#rates button"))
  item.addEventListener("click", () => applySpeed(Number(item.dataset.rate)));
one("#previous").addEventListener("click", () => step(-1));
one("#next").addEventListener("click", () => step(1));
for (const event of ["loadedmetadata","timeupdate","seeked"]) player.addEventListener(event,showPosition);
player.addEventListener("error", () => {
  one("#desc").textContent = "浏览器无法播放这段影像。请点击「打开原片」用本机播放器观看。";
});
select(0);

const dialog = one("dialog");
for (const [key, name, subtitle] of plates) {
  const button = element("button");
  const image = element("img");
  image.loading = "lazy";
  image.src = "steps/" + key + ".jpg";
  image.alt = name;
  button.append(element("strong", name), image, element("span", subtitle));
  button.addEventListener("click", () => {
    player.pause();
    one("dialog strong").textContent = name;
    one("dialog img").src = one("#full").href = image.src;
    one("dialog img").alt = name + "。" + subtitle;
    dialog.showModal();
  });
  one("#plates").append(button);
}
one("#close").addEventListener("click", () => dialog.close());
dialog.addEventListener("click", e => { if (e.target === dialog) dialog.close() });
