# 女法师 C2.1 · 画稿来源与完整提示词

[评图册](review.html) · [图纸和取舍](README.md) · [独立实物](../../originals/README.md)

本批用内置图像生成工具，输入和返回的文件路径见下表。共存下 12 张未经修图或重新编码的原稿。另有 5 次请求被图像工具拦截，未返回图，不列入产出，没有切到命令行或外部服务。下列英文为实际输入记录，里面的预期与实际结果会有出入。取舍以[逐张复核](README.md)与用户意见为准。

[01b](plates/01b-diagonal.png) 与用户贴回的图逐字节一致。其 SHA-256 为 `f13bc358ce052ab43328b93f19d0fbe7d2f8f8eb23938b581fd5f42c65b45d0a`。01c 只查间距。用户指出体积损失后，后续新图均未把 01c 当作参考。另制的剖线、量尺、明暗推演与姿态放样来自图纸数据。头部透明投影及来源实拍由 Blender 输出。总览和对照板由原稿、原件渲染和文字排版，技术图不计入生成画稿张数。

| 记录 | 用途 | 时间 UTC | 输入顺序 | 输出 |
|---|---|---|---|---|
| [01a](#01a-fours) | 正侧背与量尺 | 18:46:01 | [open.jpg](../../../c1/r06/game/open.jpg) · [east.jpg](../../../c1/r06/game/east.jpg) | [原稿](plates/01a-fours.png) |
| [01b](#01b-diagonal) | 形体主参考 | 18:47:18 | [01a-fours](plates/01a-fours.png) | [原稿](plates/01b-diagonal.png) |
| [01c](#01c-diagonal) | 间距对照 | 18:48:16 | [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png) | [原稿](plates/01c-diagonal.png) |
| [02a](#02a-bones) | 骨架示意 | 18:49:20 | [01a-fours](plates/01a-fours.png) | [原稿](plates/02a-bones.png) |
| [01d](#01d-cardinal) | 正向补稿 | 18:53:05 | [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png) | 未返回图 |
| [03a](#03a-shoulders) | 肩带与腰腹 | 18:54:15 | [01b-diagonal](plates/01b-diagonal.png) | [原稿](plates/03a-shoulders.png) |
| [03b](#03b-scapula) | 提臂 | 18:55:25 | [03a-shoulders](plates/03a-shoulders.png) · [01b-diagonal](plates/01b-diagonal.png) | [原稿](plates/03b-scapula.png) |
| [04a](#04a-arm) | 松臂和屈肘 | 18:56:38 | [01b-diagonal](plates/01b-diagonal.png) · [03a-shoulders](plates/03a-shoulders.png) | [原稿](plates/04a-arm.png) |
| [04b](#04b-rotate) | 翻掌 | 19:00:22 | [01b-diagonal](plates/01b-diagonal.png) · [04a-arm](plates/04a-arm.png) | [原稿](plates/04b-rotate.png) |
| [04c](#04c-grip) | 右手握放 | 19:01:21 | [01b-diagonal](plates/01b-diagonal.png) · [04b-rotate](plates/04b-rotate.png) | [原稿](plates/04c-grip.png) |
| [04d](#04d-palm) | 掌弓和左手 | 19:02:25 | [01b-diagonal](plates/01b-diagonal.png) · [04c-grip](plates/04c-grip.png) | [原稿](plates/04d-palm.png) |
| [05a](#05a-leg) | 腿部补稿 | 19:05:34 | [01b-diagonal](plates/01b-diagonal.png) | 未返回图 |
| [05b](#05b-knee) | 膝前和腘窝 | 19:06:49 | [01b-diagonal](plates/01b-diagonal.png) · [04b-rotate](plates/04b-rotate.png) | [原稿](plates/05b-knee.png) |
| [05c](#05c-foot) | 踝足 | 19:07:43 | [01b-diagonal](plates/01b-diagonal.png) · [05b-knee](plates/05b-knee.png) | [原稿](plates/05c-foot.png) |
| [07a](#07a-light) | 整身四光补稿 | 19:14:02 | [01b-diagonal](plates/01b-diagonal.png) | 未返回图 |
| [08a](#08a-balance) | 移重补稿 | 19:16:33 | [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png) | 未返回图 |
| [08g](#08g-staff) | 持杖铅笔补稿 | 19:28:16 | [05-projection.jpg](05-projection.jpg) · [01b-diagonal](plates/01b-diagonal.png) · [05-idle.png](../05-idle.png) | 未返回图 |

<a id="01a-fours"></a>
## 01a　正侧背与量尺

2026-12-21 18:46:01 UTC · [01a-fours.png](plates/01a-fours.png)

输入依次为 [open.jpg](../../../c1/r06/game/open.jpg) · [east.jpg](../../../c1/r06/game/east.jpg)。

SHA-256　`1b7b2c4f48d5e227106fcd833bfb24ed48a7d4e9ddce7c455edfa8042421bf01`

```text
Use case: stylized-concept. A precise character design turnaround painting for a fantasy game, not a photograph. Wide landscape 3:2 sheet with exactly FOUR complete standing figures evenly distributed left to right: strict frontal facing camera, true profile with nose pointing RIGHT, straight back, true profile nose pointing LEFT. Show one and the same adult female mage (mid-twenties) in her neutral modeling pose. Images 1 and 2 are the existing sculpture of her face, exact identity references. Preserve her understated, calm oval face, gentle cheekbones, neutral mouth, clear eyes, center-parted waved hair, comb the long hair up into a tidy small braided bun to reveal the entire shoulder blade and nape. No locks on the shoulders.
Professional concept artist, refined classical atelier drawing with extremely precise graphite edges, silvery blue-grey gouache volumes on a seamless warm off-white page. White plaster face, hands and feet. She wears a single plain, solid, modest, opaque matte pale desaturated slate-blue training unitard from base of neck to wrists and ankles. Fully covered chest, torso, hips, arms and legs. Smooth unbroken fabric, zero folds, no seams, no patterns, no accessories, no gloss, never sheer. No nudity or sexual detail. This is about weight, silhouette and bony landmarks. The same sober low A on all four: looking perfectly level, tall and relaxed, steady, feet planted hip joint width (ankle centers about one head HEIGHT apart), parallel, bare feet, both legs long and very nearly straight, level pelvis, low arms ONLY 13 degrees away from vertical on each side. Naturally loosely curled fingers below crotch at upper thighs, hands neither rigid nor splayed. Make the contours specific and sculptural, NOT a rubber mannequin. Compact adult 7.8 heads from sole to skull, skull-to-chin is 13 percent of standing height, do not make tiny heads. Long-limbed, graceful and capable distance walker, not waiflike, sturdy ribcage with natural waist. Open shoulder line, clavicles spread outward to distinct firm acromion planes, subtle deltoid caps, neck supported, soft narrow elbow and tapered forearm. Distinct patella planes nestled between teardrop and lateral thigh, straighter shin front, staggered inner/outer calf peaks, defined Achilles and ankle bones. Do not exaggerate muscles, bust, hip or lumbar arch. Barely visible fine horizontal ground line, no text, no labels, no rulers. Common scale and same shared ground line, each person at least 91% of sheet height. Soft key from upper left. No depth effects, no scenery.
```

<a id="01b-diagonal"></a>
## 01b　形体主参考

2026-12-21 18:47:18 UTC · [01b-diagonal.png](plates/01b-diagonal.png)

输入依次为 [01a-fours](plates/01a-fours.png)。

SHA-256　`f13bc358ce052ab43328b93f19d0fbe7d2f8f8eb23938b581fd5f42c65b45d0a`

```text
Use case: identity-preserve. Companion sheet for the supplied 4-view character sheet. Preserve precisely the same woman, proportions, cool gray blue matte seamless opaque long sleeved training unitard enclosing her from neck to wrists and ankles, no folds anywhere, same 7.8 head proportions, same level low A stance, feet apart under hips with nearly straight relaxed legs, same tied-up bun, eyes level and calm. Change ONLY the four camera angles to the intermediate diagonal views between the previous directions. Entire body at true oblique angles including feet, pelvis and shoulders, NOT just the head. Four complete figures on the same line on a wide 3:2 page, no text. LEFT to RIGHT: 1 front three-quarter view looking towards screen RIGHT, 2 rear three-quarter view facing away angled towards screen RIGHT, 3 rear three-quarter facing away and angled towards screen LEFT, 4 front three-quarter looking towards screen LEFT. All at 40-45 degrees off frontal or posterior, no profile, maintain same lighting from paper upper LEFT in all views. Sculptural, exquisite edges and tonal drawing, soft graphite, slightly stronger cast shadows tracing the planes at scapular ridge and deltoid, subtle lateral curve to posterior upper arm, inside and outside of knee specific, broad mass in thigh flows towards teardrop over knee; slight asymmetry of calf muscles and elegant Achilles, heel touches baseline. Show both arms, both feet, no overlapping figures, no straps or crinkles, no decoration, no perspective. Keep the quiet world and discipline of the first drawing.
```

<a id="01c-diagonal"></a>
## 01c　间距对照

2026-12-21 18:48:16 UTC · [01c-diagonal.png](plates/01c-diagonal.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png)。

SHA-256　`3ba922e65e3c17230239aea2d3468835340d81f2b19222b0ae2a8b966627f19d`

```text
Use case: precise-object-edit. Revise reference ONE (four diagonal turnaround drawings). Keep all four three-quarter orientations, exact same adult woman, shoulders, stance, proportions, same off-white paper and scale. Restore the plain professional athletic training suit of reference TWO. The garment has a totally opaque, modest, double-lined SMOOTH, gently rounded, broad and unified chest panel like a flat matte athletic compression top, absolutely NO anatomical point details showing through the fabric anywhere, no folds or shiny textures. All torso and hip areas completely covered. Refine the pose to the exact low-A of ref TWO; move the relaxed arms just a little laterally away from her flanks to leave daylight between fingers and legs, while preserving elbow, wrist and feet. Maintain high quality graceful planar modeling of the shoulder blades, upper arms and shins. Keep all 4 figures complete, full length; leave paper margins all around. No labels or text or ground decorations.
```

<a id="02a-bones"></a>
## 02a　骨架示意

2026-12-21 18:49:20 UTC · [02a-bones.png](plates/02a-bones.png)

输入依次为 [01a-fours](plates/01a-fours.png)。

SHA-256　`45d6d6ddb59c3c619f1dcc05bfb23bd2ef13ddad2192f53a636335e57aa42ec1`

```text
Use case: scientific-educational. Professional visual anatomy drawing for an adult character design book. Build a technical skeletal study of the supplied adult character turnaround. On warm white drawing paper show the identical first THREE silhouettes of Image 1 in order: full straight FRONT, exact true SIDE nose facing right, exact BACK, one row equal scale. No fourth figure. Trace the woman's outer contour and outline of her plain smooth gray-blue fully covering training suit as a light blue precise fine line and faint flat blue-gray silhouette. Leave the face and bun exactly indicated as a clean light graphite outline cameo. Inside the three silhouettes, draw the corresponding bony structure from the neck down to feet in beautifully precise understated graphite and warm umber pen and pale ivory wash. An educational musculoskeletal drawing for a sculptor, no text or decorations. Very legible bones and joint landmarks in each correct direction. Distinguish clavicles from scapulae, glenohumeral joints from acromia, spine and sacrum, ribcage egg tapering towards a neutral pelvis, femoral necks, patella in front of knee only, narrow lateral fibula, radius on thumb side, ulna at elbow. Capture S curve of standing spine in the side. Keep relaxed low A positions, same arm angle, level chin, full length of feet and hands. No exaggerated lordosis, neutral eye level, standing straight, distance between feet about one head height. Anatomically coherent, scientific and delicate, no body horror, no skin or nudity, no fabric creases, no words or numbers or arbitrary circles. High-res landscape sheet.
```

<a id="01d-cardinal"></a>
## 01d　正向补稿

2026-12-21 18:53:05 UTC · 未出图

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png)。

```text
Use case: identity-preserve. Image ONE is the director's chosen organic figure model, copy its EXACT body volumes and tonal modeling. Make its companion sheet of orthogonal views. Use image TWO strictly as a guide to the lineup positions, pose, height and hair. Do NOT copy image two's flatter simplified modeling. Show four entire matching figures on warm ivory paper as in image two, front, exact profile facing screen right, back, opposite profile facing left. Image one specifies the face, calmness, soft athletic physique, shoulders, natural weight of upper torso, upper back, subtle surface of abdomen and flanks, hip and thighs, elbow, patella, calves and tendon relief. Preserve the sense of organic weight, surface direction changes and sculptural tension. Young adult female mage, with the exact same fully opaque, wrinkle-free long-sleeve high coverage slate grey training unitard, pure matte and precisely form following. Show natural subtle muscular planes through the surface, like an art academy figurative maquette. No thick garment or padding, no fashion panels, no fabric folds, no smoothing or blurring of muscular forms. Clear clavicular ridge, real plane breaks at the deltoid and scapulae, soft triceps, knees with inner thigh teardrop and quiet plane under patella, inner calf lower than outer, pronounced transition into Achilles. NOT bodybuilder definition. Full figures, same 7.8 adult head units, head 13% of standing height, low A with easy fingers, nearly straight legs, feet hip socket width on one fine baseline. Oblique northwest studio light enhancing the form. Delicate graphite and gouache. Only the four views, no labels, no text.
```

<a id="03a-shoulders"></a>
## 03a　肩带与腰腹

2026-12-21 18:54:15 UTC · [03a-shoulders.png](plates/03a-shoulders.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png)。

SHA-256　`ec62eb08a4b8686b1f16ab28bf365978c33bd3d9860a16b2ff08315f71ced438`

```text
Use case: scientific-educational. Professional sculptor's study sheet, classical graphite on lightly textured ivory paper. Image 1 is the approved gray exercise costume and character, original grown adult female sorceress. Focus on the SHOULDER GIRDLE. Three clearly separate large studies in one wide landscape frame, each limited to the region from ear height to the waist, same scale and open upright posture. No full figures. Left: anterior oblique including neck and shoulder. Centre: strictly lateral profile, show back of neck and shoulder cap continuing into upper arm. Right: posterior three-quarter showing BOTH shoulder blades and taper of back into waist. In every study she is fully clothed in the same dark blue-grey matte seamless long sleeve gym uniform as the reference. No folds, decoration or padding. The fabric is entirely opaque and fitted as in the reference. Tied back hair, neck completely visible. Her shoulders are supported, neither raised nor slouched. Shape light from top-left to describe real 3-dimensional planes: pit of neck, collarbone from sternum up and out towards the acromion, short plane change to shoulder cap, the deltoid into upper arm, blade ridge at back, posterior axillary fold and subtle flank oblique planes. Strong sense of underlying anatomy with broad masses and very fine transitions of reflected light. Slender naturally athletic adult, not bulky. Precise drawings to inform sculpting, not fashion; no text, arrows, labels or frames.
```

<a id="03b-scapula"></a>
## 03b　提臂

2026-12-21 18:55:25 UTC · [03b-scapula.png](plates/03b-scapula.png)

输入依次为 [03a-shoulders](plates/03a-shoulders.png) · [01b-diagonal](plates/01b-diagonal.png)。

SHA-256　`f6a46099aba89f537b46aa82e1210b74ad0a33649a9217ea8383b2c84290acae`

```text
Use case: stylized-concept. A sculptor's high-end WHITE CLAY figure study. Wide 3:2 landscape, simple dark blue-gray studio background. IMAGE 1 is the graphite upper back model for this study, especially its third view. Image 2 supplies the proportions. Produce a clean 2 by 2 grid of four separate equal-size studies of her UPPER BACK in the exact same pure posterior view with her head upright facing straight away. Crop all four to nape through waist, long hair tucked away in the same little braided bun, shoulders and arm roots visible. No head needed above lower ears. She wears the same wrinkle-free opaque long-sleeve high-neck fitted sports suit, represented as pure ivory plaster throughout, no fabric textures. The four views show ONLY HER LEFT ARM (screen left from the rear) lifting, in order from upper left, upper right, lower left, lower right: fully lowered near vertical, 40 degrees outward, 85 degrees out almost horizontal, then 130 degrees diagonal upwards. Keep the right arm relaxed down on screen right the entire time. Keep most of upper arm visible, crop the forearm as necessary, no hands. Exhibit how the shoulder blade, collar and the muscle planes of her upper back shift with each lift. Broad back curves, palpable scapular spine, soft triceps, supported neck. Show the scapula rotating with the lifted upper arm, retaining a round, substantial deltoid cap even when raised. Slender, same adult physique with subtle athletic definition. Directional raking light grazing the back from upper left revealing the form. This is an educational figurative sculpture plate with all four napes, no lettering, no numbers, no border or divider.
```

<a id="04a-arm"></a>
## 04a　松臂和屈肘

2026-12-21 18:56:38 UTC · [04a-arm.png](plates/04a-arm.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [03a-shoulders](plates/03a-shoulders.png)。

SHA-256　`2e72b0738ea69033ea5004c91627fee7ea5c26fd7f105b8c894c1c369aa45f53`

```text
Use case: scientific-educational. For the same adult woman and plain matte slate-blue long-sleeve athletic training suit of input 1, a classical sculptor's dedicated ARM plate. Only the arm, from broad connection of shoulder down to fingertips, precise tonal graphite on warm ivory paper. Four evenly spaced vertical arm studies of the SAME right arm, hanging weight naturally from above with relaxed fingers, same scale. First view anterior, second from thumb side, third posterior three-quarter with olecranon visible and fourth elbow bent 65 degrees seen in profile, wrist and hand extending forward. Include a small hint of ribcage at shoulder, fade it away to keep forearms and fingers isolated. Each has a different genuine rotation. Study of elegant physically capable but not muscularly bulky adult physique. The sleeve should show anatomically nuanced changes of plane like in the reference, supple seamless fitted matte blue-grey all the way to wrist, no wrinkles, thin uniform edge at wrist, white plaster hand. Capture the soft weight and asymmetry of deltoid terminating on the lateral humerus, the triceps mass, subtle notch on elbow outside, the cut of the elbow inside, brachioradialis and extensor group high on the forearm tapering to a slim asymmetric bony wrist. Explicit difference of thickness in upper and lower arm, a few broad forms, never tubing or ornamental muscle striations. Hands quiet with natural finger cascade, five digits. Darker raking soft light from upper left. Wide 3:2 horizontal sheet, no text, arrows, diagrams, borders or ruler.
```

<a id="04b-rotate"></a>
## 04b　翻掌

2026-12-21 19:00:22 UTC · [04b-rotate.png](plates/04b-rotate.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [04a-arm](plates/04a-arm.png)。

SHA-256　`81cb936f452b8ad221ac3e13299281566171ff66ab5102ed1159f51a196e7062`

```text
Use case: scientific-educational. A precise sculpture atelier plate for a game figure modeler. The adult mage's right forearm mechanics. Use image 1 for very natural softly modelled muscle and subcutaneous mass of her arm. Image 2 for proportions of her arm only. Turn it into a study of three tactile fine matte white plaster casts. Landscape page. Three stacked rows, no grid or dividers on light cool gray studio ground. All three casts point horizontally to the RIGHT like a row of keys, isolated and widely separated. Same exact almost-side view slightly above, same upper arm descends from a short cut halfway down the upper arm at left, elbow bent a right angle on left, forearm and hand extending to the right. Long wrist, whole resting hand including fingers fully visible in each. Large fill the width neatly. Top cast forearm supinated, palm open UP with fingers naturally curved up and thumb on near side. Middle cast halfway rotation thumb UP, hand in relaxed handshake. Bottom pronated, back of hand uppermost fingers relaxed DOWN, thumb now on far side. Show the change in direction of the brachioradialis and extensor muscles all along the forearm while keeping the ulnar elbow tip stable. Distinct human dimensionality, believable asymmetrical shafts, tiny bony points on both edges of wrist, softened muscle flows taper gradually to the bones. Physical sculpture of an arm, one consistent unbroken white clay surface with subtle grazing light, absolutely no bracelet, no sleeve lines or folds or clothing texture, no color, lettering, keys, labels, border or watermarks. No torso or other items.
```

<a id="04c-grip"></a>
## 04c　右手握放

2026-12-21 19:01:21 UTC · [04c-grip.png](plates/04c-grip.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [04b-rotate](plates/04b-rotate.png)。

SHA-256　`1d961f6aa7d4ab8ad364d9ddce68ad3d2a8384b9b217eb1d12719cdea6c688e3`

```text
Use case: scientific-educational. A beautiful classical sculptor’s hand study on warm vellum. Two images stacked one above another, same exact right hand of this adult mage from image 1. Matte ivory plaster sculpture in soft raking light. Very sharp, tactile modelling of short nails, broad knuckles, thumb web, subtle veins, soft pads and tendons. Only right hand and bare plaster wrist, from the side, wrist enters horizontally from LEFT. We see the BACK of the right hand as in the MIDDLE row of input 2. Thumb is above, pinky below. At the top, right hand has just released, little finger most curled, index extends further, thumb raised, no rod present. Below, same view and wrist. Right hand holds a straight slim VERTICAL satin dark bronze rod ca. 26mm diameter, with a loose light walking staff grip about chest height. Thumb at top across far side. All four finger knuckles clearly identifiable with small offsets along natural arc, four fingers curve around to far side hiding a section of the rod completely in this outer view, no fingers merging, no extra thumbs. Thumb and fingertips can be partly occluded as in life, slightly relaxed little finger tails the rest. Fifth finger below, not extended straight out. A modest short segment of vertical round dark staff above and below the fist. No ornament on the staff. The wrist is gently straight, neither kinked up nor down. Convey agency and the choice to let go. No arm above elbow, no clothing, no text numbers labels arrows or marks. Close in to fill the page.
```

<a id="04d-palm"></a>
## 04d　掌弓和左手

2026-12-21 19:02:25 UTC · [04d-palm.png](plates/04d-palm.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [04c-grip](plates/04c-grip.png)。

SHA-256　`0f477dbf79ae598b61006f19dd322bea752ac5b9934f8322862ac5a14952ceb5`

```text
Use case: scientific-educational. A horizontal 3:2 atelier hand drawing for the mage. In the warm silverpoint and soft grey ink wash style of ref 1. One page, only TWO hand sketches. Closeup. LEFT three fifths: see the opposite side of the grip in image 2, turn the viewer around 180 degrees, look at the inside of the mage's own RIGHT hand holding a vertical dark wooden walking stick. Forearm enters from the RIGHT extending horizontally to the LEFT. The palm side of this right hand is facing us. Four relaxed fingertip pads visible on the LEFT curving around a slim smooth vertical rod one thumb-width thick. The thumbnail MAY touch the index finger from above, relaxed, thumb comes toward us from upper RIGHT curling left. Base of palm on viewer's right near wrist is softly padded. The rod itself stays upright, continues to top and bottom edges; relaxed, not clenched. RIGHT third of sheet: totally separate sketch of her resting LEFT hand beside her thigh (no thigh drawn). Forearm vertically enters from top, metacarpals seen in oblique lateral view, fingers hanging down under gravity with an irregular cascade, little finger more curved, thumb relaxed. Each hand five fingers. Refined human anatomy, supple flowing silhouette, no exaggerated sinews. Focus on the hands and distal few inches of forearm only. Matte unbroken white clay, no bracelets or clothing texture. No text, no letters, no other views.
```

<a id="05a-leg"></a>
## 05a　腿部补稿

2026-12-21 19:05:34 UTC · 未出图

输入依次为 [01b-diagonal](plates/01b-diagonal.png)。

```text
Use case: scientific-educational. Sculptor's atlas of lower limb volume for a game artist. Reference is our approved quiet, athletic adult mage in an opaque matte blue-grey seamless gymnastics unitard. Match precisely the actual build, understated soft human mass and delicacy of the reference. A landscape page, exquisite tonal silverpoint pencil on warm off-white paper. Only her legs from natural waist to toe tips, never the arms. Four very large drawings at the same height and scale, aligned floor, all four grounded whole feet. Front, strict right profile facing to the right, posterior three-quarter, and straight back. Neutral standing, straight but not locked knees, heels on ground. Feet comfortably DIRECTLY BELOW HIP JOINTS. Plain blank background. Preserve the weight, fullness of the thighs and dimensional bone landmarks much more carefully than a standard turnaround. Perfectly smooth fitted gray-blue training coverall with no decoration or hems, no fabric wrinkles, no highlights from fabric, covers waist, pelvis and both legs through ankles as in the reference, white sculptural feet. Soft natural transitions with actual planes visible: muscle and softer planes of side hip feed into upper thigh, gentle sweep of lateral thigh, a second shorter medial mass lower toward knee, softened bony planar kneecap with a front edge and notch below, shallow valley of back of knee; gentle flatter front of tibia and distinctly staggered inner (lower) and outer (higher) calf muscles, narrowing Achilles tendon and asymmetric ankles. Use steep sidelight from upper left to make that modulation tangible. Never bodybuilding, no exposed anatomy, no drawn seam, no boots, no costume, no fabric texture. No writing or captions or border.
```

<a id="05b-knee"></a>
## 05b　膝前和腘窝

2026-12-21 19:06:49 UTC · [05b-knee.png](plates/05b-knee.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [04b-rotate](plates/04b-rotate.png)。

SHA-256　`2e1ee0f2ef2c78d882103a5452180e2406b3aac31cd7407a73aaae10c38a87a3`

```text
Use case: scientific-educational. Art school plaster study. Elegant wide card with SIX white plaster KNEE casts, each one cropped just to knee region only, from mid-thigh down to calf; clean flat plaster cuts at each end, floating against a quiet grey stone background, like an academic sculptor's reference. Similar composition and subtly tactile sculpted plaster of image 2, and the size, shape, human anatomy and soft rounding of the knee joints of the athletic adult mage in image 1. Two rows, three columns. Top row SAME outer side profile view of a right knee, shin vertical, forward points right. From left to right: (1) relaxed extended knee (2) slight bend, thigh angles 20 degrees (3) knee bends 65 degrees with thigh going back left markedly and shin vertical. Bottom row of three extended weight-bearing knees: (4) straight front to see the kneecap and flat of the shin (5) three-quarter to read the medial mass just above patella, quadriceps and tibial tuberosity (6) straight posterior to see the popliteal hollow, hamstrings, and unequal calf bellies. Nice planar bones, real human transitions through weight and gravity. Smooth, lightly athletic, never shredded. Grazing softbox light from upper left striking the small planes. No other anatomy. No textures, clothes, props, lines, text, numbering or watermarks. Equal spacing with all casts fully inside the sheet, clear gap between rows.
```

<a id="05c-foot"></a>
## 05c　踝足

2026-12-21 19:07:43 UTC · [05c-foot.png](plates/05c-foot.png)

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [05b-knee](plates/05b-knee.png)。

SHA-256　`a406bef80dfe5310b3315b51a7637fcd2e6809d0614df053681bb755d97f3c47`

```text
Use case: scientific-educational. Standalone art school anatomical casts study for character modeling. A wide three-to-two landscape plate in the light of a softly raking northern studio lamp, cool gray background. Four clean matte off-white plaster casts of the same adult woman's unshod lower shin and foot only. Academic sculpture materials and subtle human bone and soft muscle specificity matching reference 2, foot shape and proportions from 1. 2 x 2 grid, generous negative space between groups, no lines or labels. Top left: RIGHT foot weight bearing, level floor, toes pointing to viewer's LEFT in exact medial side view, big toe closest, visible arch, heel flat. Top right: same RIGHT foot toes now pointing to viewer's RIGHT, weight on floor, outside lateral view, little toe closest, outside ankle low and toward heel. Bottom left: straight back of the same heel standing flat to see the Achilles tendon and its channel on either side approaching the heel, unequal ankle bones and natural stance. Bottom right: the foot rolling forward in first push off, ball of the foot and toes touching the floor and heel gently rising, side three-quarter view. Study the planes of the tibia with believable asymmetry, Achilles narrowing toward back of ankle, wider calcaneus and weight on soft heel pad. Realistic adult foot size with five natural slightly staggered toes and smooth joints, reassuring natural shapes. Matte ivory plaster, academic studio background, charcoal gray contact shadow and soft light from upper left. No head, body, shoes, textiles, text, letters, lines or other objects.
```

<a id="07a-light"></a>
## 07a　整身四光补稿

2026-12-21 19:14:02 UTC · 未出图

输入依次为 [01b-diagonal](plates/01b-diagonal.png)。

```text
Use case: scientific-educational. Classical value study for the character sculptor. Image 1 is the approved volume of the adult mage. Use the leftmost of her four views as geometry AND viewing angle. Draw a clean lineup of four copies of this SAME finished white plaster figurine, each photographed as a study of studio lighting. All four in the same near-front three-quarter angle facing toward the right of viewer. Not a turnaround, these are FOUR LIGHT DIRECTIONS. Same relaxed pose, heels grounded, compact braided updo so we see her shoulders, head level, space by the wrists. Every figure fully visible, precisely same height and the exact same camera. Long-limbed, an adult. Opaque seamless matte athletic one-piece covers her completely from base of neck to wrists and ankles, matching the subtly modeled anatomical specificity of image 1 across deltoid, ribs, waist, hips, unequal calves and knees. Render the whole in warm ivory statuary plaster, including the suit. No cloth folds, no additional panels. Soft naturally modeled contours. Matte neutral dark grey gallery backdrop and short contact shadow on floor. Four DIFFERENT lighting conditions, ordered left to right: (1) very wide frontal diffuse cloudy light, soft weak shadows; (2) diagonal small softbox from high at upper left, clear planes; (3) hard directional grazing light from extreme viewer left at low angle, almost half the statue very dark, hard shadow edge; (4) a single dramatic overhead lamp straight down, eye sockets and chin deep shadows, nearly horizontal bands of light over the shoulders and knees. No labels or text, no plinths. Beautiful academic charcoal value study of four plaster casts, not a photo of a real person. 3:2 horizontal page.
```

<a id="08a-balance"></a>
## 08a　移重补稿

2026-12-21 19:16:33 UTC · 未出图

输入依次为 [01b-diagonal](plates/01b-diagonal.png) · [01a-fours](plates/01a-fours.png)。

```text
Use case: scientific-educational. Professional game animation pose planning chart on warm ivory paper. Three straight front view gesture studies of the same fully clothed adult mage in her exact plain, opaque, matte slate-blue, long-sleeved ankle-length gymnastics suit and tied braids from image one. Maintain her actual proportions, quiet expression and subtle dimensional muscles of her shoulders, arms and legs, no equipment or other clothing. Draw in the same delicate tonal pencil style as image one, rich form shadow on ankles, knees, extensor tendons, collarbones, little sloping upper planes of shoulders. Full bodies hair through grounded feet. Three readings of WEIGHT, not three different outfits. A quiet, upright adult scholar pauses mid-walk. Keep her looking forward, feet hip distance apart and planted flat. Hands resting freely alongside the thighs, softly curled unequal fingers, no fists. Left image: standing normally, BALANCED on both legs, shoulders relaxed and level. Center image: supported by HER LEFT LEG (the leg on the RIGHT side of the picture) with left hip a little higher, torso settled toward that foot. LEFT support leg is long, almost straight. Right knee softly relaxed with that right foot just a little forward. Left shoulder a little lower than right, head still level. Right image: distinct OPPOSITE weight shift onto HER RIGHT LEG on our LEFT, with right hip higher, left knee softly forward, shoulder line opposing that of the pelvis, maintaining standing height. Noticeable and graceful asymmetric gestures like someone able to walk at once. No swaying theatrically, no crossing legs, no squats, no leaning on anything. Three complete figures at same scale on one ground line. Blank warm-white background. No captions, callouts, labels, diagrams or graphics. Wide 3:2 page.
```

<a id="08g-staff"></a>
## 08g　持杖铅笔补稿

2026-12-21 19:28:16 UTC · 未出图

输入依次为 [05-projection.jpg](05-projection.jpg) · [01b-diagonal](plates/01b-diagonal.png) · [05-idle.png](../05-idle.png)。

```text
Use case: stylized-concept. A professional game art production turnaround of the adult scholar mage holding her staff, seen front, exact right side profile and from behind. Three views. The first input is our approved measured pose diagram for this costume fitting. Keep her as a fully clothed character wearing only the plain matte opaque slate-blue long-sleeved, high crewneck ankle-length gymnastics unitard and plain light flat ballet practice shoes from image 1. Her staff, reassuring level gaze, partially braided long wavy hair and quiet otherworldly presence match that study. Convert this schematic to a gently modelled graphite concept drawing, as good as the second reference, on warm vellum. Keep the vitality and nuanced planes of shoulder cap, elbows, forearms, knees, shin, calves and relaxed fingers from the second input. Strong directional light from upper left. Plain, no belts or fabric wrinkles. Third reference is the same character in her ceremonial gown; take ONLY her expression, decorative leaf tip of staff, poise and presence from that reference. Do not put the robes into the practice drawing. Preserve simple light shoes. A little weight on HER LEFT LEG, her right foot closer to the camera by a third of a shoe length. Both soles fully on the same floor, shoulders relaxed and eyes level. The long thin dark vertical rod with a single small blue leaf gem at the top is held lightly in HER RIGHT hand. At front this is screen left, in profile she faces right with staff just in front of the toe, from the back the staff must be on the RIGHT of the image. Top of jewel at chin height. Match the first diagram's distances, slight bend of forward right knee, length of arms and stagger of feet, staff touching floor lightly to outside of right foot. Same calm adult, same face and body proportions. Nothing cropped. Limit page to these three equally tall figures evenly spaced on light cream background with quiet graphite floor shadows. No writing or graphics of any kind, no guides. Horizontal landscape 3:2.
```
