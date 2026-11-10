# MangaWeb Theater Stage → Flutter implementation specification

> Энэ файлыг Flutter/Dart project дээр ажиллах AI coding agent-д бүхэлд нь өгнө.
> Зорилго нь MangaWeb Home page-ийн одоогийн Theater Stage UI/UX-ийг Android,
> iOS болон шаардлагатай бол Flutter Web дээр харагдац, хөдөлгөөн, interaction-ийн
> хувьд аль болох яг адил native Flutter implementation болгох юм.

---

## 1. AI agent-д өгөх үндсэн даалгавар

MangaWeb-ийн React Theater Stage-ийг автоматаар transpile хийх гэж оролдохгүй.
Энэ specification-ийн дагуу Flutter widget, painter болон animation болгон native
хэлбэрээр дахин бүтээ.

Шаардлага:

1. Одоогийн backend болон database-ийг өөрчлөхгүй.
2. Flutter client нь одоогийн HTTPS API-аас Home `HERO` item-уудыг авна.
3. Theater нь reusable, feature-level widget байна.
4. Business logic, API client болон navigation-ийг visual widget дотор хатуу
   холбохгүй; callback/repository-аар оруулдаг байна.
5. Android, iOS, жижиг mobile, tablet болон Flutter Web responsive байна.
6. Reduce Motion accessibility тохиргоог хүндэтгэнэ.
7. Хөшиг, spotlight, poster coverflow, autoplay болон бүх gesture-ийг энэ
   specification-д заасан байдлаар хэрэгжүүлнэ.
8. Эхний implementation-д дизайныг “сайжруулах”, өнгө солих, status badge нэмэх,
   текст нэмэх зэрэг дур мэдсэн өөрчлөлт хийхгүй.

---

## 2. Эх React implementation-ийн бүтэц

Одоогийн implementation дараах үүргийн хуваарилалттай:

| Source concept | Үүрэг | Flutter equivalent |
|---|---|---|
| `TheaterStage` | Root, reduced motion, бүх layer угсрах | `StatefulWidget` + root `Stack` |
| `StageBackdrop` | Хана, шал, spotlight | `CustomPaint`, gradient `Container` |
| `StageCurtains` | Хоёр хөшиг, SVG valance, алтан хүрээ | `AnimatedBuilder`, painters/SVG |
| `StageCarousel` | 3D coverflow, gesture, autoplay, navigation | Stateful carousel/controller |
| `StagePosterCard` | Алтан poster frame, image, dim overlay | `Container`, `ClipRRect`, image |
| `useIsDesktop` | 768px breakpoint | `LayoutBuilder`/`MediaQuery` |
| `stage.css` | Бүх custom visual material | Flutter decoration/painters |

Хэрэв original repository бас байгаа бол reference source:

- `client/src/components/reader/stage/TheaterStage.tsx`
- `client/src/components/reader/stage/StageBackdrop.tsx`
- `client/src/components/reader/stage/StageCurtains.tsx`
- `client/src/components/reader/stage/StageCarousel.tsx`
- `client/src/components/reader/stage/StagePosterCard.tsx`
- `client/src/components/reader/stage/useIsDesktop.ts`
- `client/src/styles/stage.css`

Энэ Markdown нь дээрх файлууд байхгүй үед ч implementation хийхэд хангалттай
байхаар бичигдсэн.

---

## 3. Flutter feature-ийн санал болгох бүтэц

Project-ийн одоогийн architecture/convention-ийг эхэлж шалга. Түүнтэй зөрчилдөхгүй
бол дараахтай төстэй бүтэц хэрэглэ:

```text
lib/features/home/theater/
  domain/
    theater_item.dart
  presentation/
    theater_stage.dart
    theater_backdrop.dart
    theater_curtains.dart
    theater_carousel.dart
    theater_poster_card.dart
    painters/
      stage_wall_painter.dart
      stage_floor_painter.dart
      spotlight_painter.dart
      curtain_painter.dart
      valance_painter.dart
      proscenium_painter.dart
  controller/
    theater_carousel_controller.dart   # зөвхөн project convention шаардвал
```

Хэт олон abstraction бүү үүсгэ. Painter тусгаарлах нь дүрслэл болон repaint
boundary-г хянахад хэрэгтэй үед л хийнэ.

---

## 4. Data contract

Theater visual-д хамгийн багадаа дараах талбарууд хэрэгтэй:

```text
TheaterItem
  id: String, required
  title: String, required
  thumbnailUrl: String?, optional
  fallbackColorFrom: Color/String?, optional
  fallbackColorTo: Color/String?, optional
```

Default fallback өнгө:

- `from = #1E293B`
- `to = #0F172A`

Public reusable widget-ийн contract:

```text
TheaterStage
  items: List<TheaterItem>, required
  onItemSelected: (TheaterItem) -> void, required
  stageTopInset: double?, optional
  autoplayInterval: Duration, default 5000ms
```

`items` хоосон бол тайз ямар ч placeholder space үлдээлгүй render хийхгүй.

API/backend detail-ийг Theater widget мэдэх ёсгүй. Home screen/repository нь API
response-ийг `TheaterItem` болгон map хийж дамжуулна.

---

## 5. Root stage geometry

Stage нь дэлгэцийн бүтэн өргөнтэй, бүх child-ийг clip хийдэг, өөрийн тусгаарлагдсан
layer context бүхий dark scene байна.

Өндрийн дүрэм:

| Viewport | Stage height |
|---|---|
| Mobile `< 768` | viewport height-ийн `42%`, min `360`, max `460` |
| Tablet `>= 768` | `520` |
| Large `>= 1024` | `600` |

Хэрэв дээр нь app bar давхарлаж байрладаг бол hard-coded `80px` шууд бүү хуул.
Flutter-ийн `SafeArea`, бодит app bar/header height болон parent layout-аас
`stageTopInset` тооц. Original mobile visual-ийн reference inset нь `80px`,
desktop дээр `0px`.

Root background:

- `#020617`
- бүх зүйл stage bounds дотор clip хийгдэнэ;
- poster-ууд хөшигний ард орж байгаа мэт болохын тулд side overflow харагдахгүй.

Responsive constants:

| Constant | Mobile | Tablet/Desktop | Large |
|---|---:|---:|---:|
| stripe width | 34 | 48 | 56 |
| gold arch width | 10 | 20 | 26 |
| floor height | 30% | 30% | 30% |
| stage top reference | 80 | 0 | 0 |

---

## 6. Layer order — өөрчилж болохгүй

Flutter `Stack`-д child-уудыг доорх дарааллаар нэм. Flutter-д сүүлд нэмэгдсэн
child хамгийн дээр paint хийгдэнэ.

```text
z0   stage background (#020617)
z0   striped wall
z0   wall grain + streaks + radial wash
z0   wooden floor + boards + sheen + light pool
z0   spotlight cone + light leak + source glow
z10  poster carousel
z15  vignette
z20  moving left/right curtain panels
z25  top SVG/custom-painted valance
z30  gold proscenium beam, columns, corners, base
z40  arrows, CTA and page indicators
```

Curtain болон frame нь pointer/touch event авахгүй. Gesture-ийг carousel болон
control-ууд авна.

---

## 7. Brand colors

Exact palette:

| Token | Color |
|---|---|
| stage background | `#020617` |
| primary gold | `#C5A059` |
| primary hover/light | `#D4B06A` |
| primary dark | `#A68546` |
| gold highlight | `#F0D9A0` |
| gold shadow | `#8A6A30` |
| primary contrast | `#1E293B` |
| card fallback dark | `#0F172A` |
| curtain darkest | `#3C0A0D` / `#4A0D10` |
| curtain middle | `#5C1216` / `#6B151A` |
| curtain light | `#7E1B20` / `#8C2126` |
| wall stripe dark | `#57231D` |
| wall stripe light | `#74332A` |
| floor board A | `#B2A086` |
| floor board seam A | `#A08E74` |
| floor board B | `#BFAE93` |
| floor board seam B | `#8F7D63` |

---

## 8. Back wall

Wall нь stage-ийн дээд `76%`-ийг эзэлнэ.

Layer-ууд:

1. Horizontal чиглэлд alternating vertical stripe:
   - dark `#57231D`
   - light `#74332A`
   - stripe бүрийн өргөн дээрх responsive `stripe width`.
2. Дээрээс доош хар shading:
   - top орчим `black 35% opacity`;
   - 30% орчим transparent;
   - доод хэсэгт `black 65% opacity`.
3. Захын vignette:
   - төв хэсэг transparent;
   - зах руу `black 55% opacity`.
4. Төвийн radial warm wash:
   - origin `50% x, 0–30% y`;
   - inner `rgba(255,238,205,0.45)`;
   - mid `rgba(255,238,205,0.14)`;
   - 72% орчимд transparent;
   - боломжтой бол `BlendMode.screen`.
5. Босоо light streak:
   - 2 logical pixel өргөн;
   - ойролцоогоор 30 pixel тутам давтагдана;
   - `rgba(255,246,225,0.09)`;
   - доошлох тусам fade хийнэ.
6. Маш сул grain/noise:
   - overlay opacity `0.18`;
   - static жижиг texture asset эсвэл deterministic painter ашигла;
   - frame бүр random noise дахин үүсгэж болохгүй.

---

## 9. Wooden floor

Floor stage-ийн доод `30%`-ийг эзэлнэ.

Харагдац:

- хана-шалны уулзвар дээр доош ууссан хар shadow;
- perspective-тэй урт модон банз;
- цайвар, бага зэрэг угаагдсан wood palette;
- төв poster-ийн доор warm elliptical light pool;
- дээрээс унасан бага opacity sheen.

Original web geometry нь floor-board plane-ийг:

- stage-ээс хоёр тал руу 30% илүү өргөн;
- нийт өргөн `160%`;
- өндөр `340%`;
- perspective `700`;
- X axis-аар `54°` налуулсан.

Flutter дээр энэ CSS transform-ийг сохроор хуулж болохгүй. Ижил харагдац авахын тулд
trapezoid floor plane-ийг `CustomPainter`-аар зурж, банзны seam-үүдийг vanishing
point руу нийлүүл. Vanishing point нь scene-ийн horizontal center, floor-ийн дээд
ирмэг орчим байна.

Board өнгө дараалан:

```text
#B2A086 → #A08E74 seam → #BFAE93 → #8F7D63 seam
```

Floor light pool:

- center x `50%`;
- floor top-оос `4%`;
- өргөн `74%`;
- өндөр `78%`;
- inner `rgba(255,232,180,0.42)`;
- middle `rgba(255,232,180,0.14)`;
- edge transparent.

---

## 10. Spotlight

Spotlight нь valance-ийн араас эхэлж, төв poster руу доош тэлсэн cone байна.

Cone geometry:

- stage top-оос эхэлнэ;
- өргөн `62%`;
- өндөр `84%`;
- polygon shape-ийн normalized point:
  - top-left `(0.46, 0)`
  - top-right `(0.54, 0)`
  - bottom-right `(0.94, 1)`
  - bottom-left `(0.06, 1)`
- gradient:
  - top `rgba(255,238,196,0.55)`
  - 30% `rgba(255,238,196,0.28)`
  - 70% `rgba(255,238,196,0.08)`
  - 96% transparent
- web blur reference `14px`, mobile `8px`;
- blend mode боломжтой бол screen.

Мөн хоёр нэмэлт гэрэл байна:

1. `spot leak`
   - left/right тус бүр 20%;
   - top нь mobile stage inset + 8%, desktop 14%;
   - өндөр 12%;
   - radial warm glow;
   - blur 10.
2. `source glow`
   - top `-4%`;
   - center x;
   - width `26%`;
   - height `14%`;
   - inner `rgba(255,244,214,0.8)`;
   - outer transparent;
   - blur 6.

Spotlight animation:

- initial opacity `0`;
- delay `800ms`;
- duration `700ms`;
- cone initial rotation `-3°`, final `0°`;
- reduced motion үед rotation байхгүй, богино fade эсвэл шууд final state.

---

## 11. Vignette

Poster болон backdrop-ийн дээр, curtain-ийн доор байрлана.

- center `(50%, 45%)`;
- төвийн эхний `45%` transparent;
- захад `rgba(2,6,23,0.72)`;
- бүх stage-ийг дүүргэнэ;
- touch event авахгүй;
- spotlight-той ижил `800ms delay + 700ms fade` орчим хэрэглэнэ.

---

## 12. Curtain panels

Зүүн болон баруун тус бүр:

- stage-ийн бүтэн өндөр;
- өргөн `62%`;
- multiple vertical fold бүхий red velvet appearance;
- дотор ирмэгт `6px` алтан braid;
- доод ирмэгт `12px` fringe;
- дотор чиглэлд хүчтэй shadow;
- гадна талд зөөлөн cast shadow.

Curtain fold palette:

- dark fold `#4A0D10`
- light fold `#7E1B20`
- middle fold `#5C1216`
- black shadow overlay opacity `0.35`
- narrow white highlight opacity `0.10`

Алтан дотор ирмэгийн gradient:

```text
#8A6A30 → #C5A059 → #F0D9A0 → #C5A059 → #8A6A30
```

Curtain motion:

- initial: хоёр panel төв хэсгийг хаасан;
- delay `250ms`;
- duration `1000ms`;
- curve `Cubic(0.22, 0.61, 0.36, 1)`;
- left panel X direction сөрөг;
- right panel X direction эерэг;
- mobile open displacement = өөрийн өргөний `80%`;
- desktop open displacement = өөрийн өргөний `84%`;
- нээгдсэний дараа хажууд curtain-ийн хэсэг үлдэнэ;
- animation дуусмагц шаардлагагүй repaint/compositing-ийг багасга.

Reduced motion үед curtain-ийг animation-гүй шууд open final position-д тавина.

---

## 13. Top valance

Valance нь дөрвөн том swag нумтай улаан дээд хөшиг.

Original vector coordinate system:

- view box `1440 × 190`;
- 4 segment, segment бүр `360` өргөн;
- үндсэн path:

```text
M0 0 H1440 V60
C1350 160 1170 160 1080 70
C990 165 810 165 720 70
C630 165 450 165 360 70
C270 160 90 160 0 60 Z
```

Fill vertical gradient:

```text
top #8C2126
45% #6B151A
bottom #3C0A0D
```

Доод braid curve:

```text
M0 60
C90 160 270 160 360 70
C450 165 630 165 720 70
C810 165 990 165 1080 70
C1170 160 1350 160 1440 60
```

Braid нь dark gold → light gold → dark gold gradient, 6 unit stroke байна.
Доор нь `#C5A059`, 12 unit, short dash fringe давхарлана.

Valance height:

- mobile: top inset + stage-ийн ойролцоогоор 11%;
- desktop: stage-ийн `19%`.

Implementation сонголт:

1. Дээрх path-ийг SVG asset болгоод `flutter_svg` ашиглах; эсвэл
2. `CustomPainter` болон `Path.cubicTo` ашиглах.

Exact appearance-ийн хувьд SVG asset route хамгийн тогтвортой.

---

## 14. Gold proscenium frame

Frame нь curtain болон valance-ийн дээр байна.

### Top beam

- бүтэн өргөн;
- өндөр = responsive arch width;
- gradient top-to-bottom:
  `#F0D9A0 → #C5A059 at 40% → #8A6A30`;
- subtle black edge, inner white highlight, gold glow.

### Side columns

- бүтэн өндөр;
- өргөн = responsive arch width;
- gradient left-to-right:
  `#8A6A30 → #C5A059 → #F0D9A0 → #C5A059 → #8A6A30`;
- 6px transparent + 2px dark маягийн horizontal fluting давталт;
- хоёр талд ижил.

### Corners

- width/height = arch width × 4;
- top gold border;
- зүүн/баруун гадна border;
- outer corner radius = arch width × 3;
- gold glow.

### Bottom base

- бүтэн өргөн;
- өндөр = arch width × 0.75;
- bottom-to-top gradient:
  `#6B5226 → #C5A059 at 60% → #E6CD92`;
- дээд талд subtle black shadow.

---

## 15. Poster card

Card aspect ratio = `3:4`.

Responsive width:

| Viewport | Poster width |
|---|---:|
| Mobile | viewport width-ийн `34%`, max `132` |
| Tablet | `180` |
| Large desktop/web | `200` |

Frame:

- padding `3`;
- radius `12`;
- gold diagonal gradient:
  `#8A6A30 → #C5A059 30% → #F0D9A0 50% → #C5A059 70% → #8A6A30`;
- base shadow `0, 10, blur 30, black 50%` орчим.

Inner image:

- radius `9`;
- clip hard edge;
- `BoxFit.cover`;
- төв poster image-г өндөр priority-аар эхэлж ачаал;
- харагдах болон дараагийн ээлжийн poster-уудыг preload;
- хол нуугдсан poster image-г бүгдийг зэрэг татахгүй.

Center poster:

- gold glow `blur 26`, opacity `0.45`;
- хар доод shadow `blur 40`, opacity `0.55`;
- image brightness reference `1.06`.

Side poster dim overlay:

```text
dimOpacity = min(abs(offset) × 0.4, 0.8)
```

Card contact shadow:

- card-аас хоёр талд 8% дотогш;
- card bottom-оос 14px доор;
- өндөр 22;
- elliptical black radial shadow.

Poster дээр series status badge бүү харуул. Одоогийн Theater design зориудаар зөвхөн
artwork харуулдаг.

---

## 16. Carousel state болон математик

State:

```text
activeIndex
entered
paused
appOrTabHidden
isDragging
availableWidth
isDesktop
```

`n = items.length`.

Тухайн item-ийн active item-ээс хамгийн богино circular offset:

```text
if n < 3:
  d = itemIndex - activeIndex
else:
  d = (itemIndex - activeIndex + n) mod n
  if d > n / 2:
    d = d - n
```

Visibility:

- mobile `maxVisible = 1`;
- desktop `maxVisible = 2`;
- `abs(d) > maxVisible` бол opacity 0, pointer event disabled.

Horizontal spacing:

```text
desktop: min(stageWidth × 0.23, 250)
mobile:  min(stageWidth × 0.40, 148)
x = d × spacing
```

3D transform:

```text
zDepth = -abs(d) × 110
rotateY = -d × 28 degrees
scale = visible ? 1 - abs(d) × 0.13 : 0.6
opacity = visible ? 1 : 0
perspective reference = 1100
```

Flutter `Transform` + `Matrix4` ашиглана. Perspective entry-г хэт хүчтэй бүү
болго. Card-ийн hit test нь зурагдсан байрлалтайгаа таарч байгаа эсэхийг шалга.

Card vertical center:

- mobile: stage top-оос `56% + 3px`;
- tablet/desktop: `50%`.

Spring хөдөлгөөний reference:

- stiffness `260`;
- damping `30`;
- Flutter spring simulation-д mass default/1.0-аас эхэлж visual comparison-аар tune хий;
- initial card: opacity 0, y +44, scale 0.9;
- initial delay: `950ms + abs(d) × 80ms`;
- хэрэглэгч opening дуусахаас өмнө interaction хийвэл үлдсэн entrance delay-г цуцал.

---

## 17. Gesture болон navigation

Carousel дараах interaction-ийг дэмжинэ:

### Tap

- center card tap → `onItemSelected(centerItem)`;
- side visible card tap → тэр item-ийг center болгоно;
- drag дууссан frame дээр санамсаргүй tap navigation бүү ажиллуул.

### Swipe/drag

- horizontal drag;
- vertical page scroll-ийг шаардлагагүйгээр block хийхгүй;
- offset `< -48` бол next;
- offset `> 48` бол previous;
- эсвэл fast flick power threshold ашигла:
  `abs(offsetX) × velocityX`, reference magnitude `10000`;
- mobile drag elasticity/response desktop-оос зөөлөн байна.

### Desktop/web keyboard

- Arrow Left → previous;
- Arrow Right → next;
- Enter эсвэл Space → active item нээх;
- carousel focusable;
- visible focus indicator байна.

### Navigation callback

Theater widget дотроос route string бүү hard-code. Parent-ийн callback ашигла.
Parent нь project-ийн `go_router` эсвэл `Navigator`-аар series detail нээнэ.

---

## 18. Autoplay болон lifecycle

Default interval `5000ms`.

Autoplay зөвхөн `items.length >= 2` үед ажиллана.

Дараах үед pause:

- хэрэглэгч drag хийж байгаа;
- desktop/web hover;
- keyboard focus carousel/control дотор байгаа;
- app background/inactive/paused болсон;
- Flutter Web browser tab hidden болсон бол боломжит lifecycle integration ашигла.

Manual next/previous хийсний дараа interval шинээр эхэлнэ. Widget dispose үед timer
болон animation controller-уудыг заавал цэвэрлэ.

---

## 19. Controls

### Arrow buttons

- зөвхөн tablet/desktop (`>=768`) дээр харагдана;
- stage-ийн хоёр талаас 20px, large дээр 32px;
- vertical center;
- хэмжээ `44 × 44`;
- circle;
- white 10% translucent glass background;
- white 10% border;
- blur reference 12;
- white icon `20 × 20`;
- layer нь curtain/frame-ээс дээр;
- touch/click target 44-өөс багагүй.

### CTA

- зөвхөн tablet/desktop дээр;
- center bottom control group;
- өндөр `40`;
- horizontal padding `28`;
- pill radius;
- background `#C5A059`;
- text `#1E293B`;
- uppercase, very bold, жижиг text;
- letter spacing reference `0.2em`;
- label default `Уншиж эхлэх`;
- gold glow `rgba(197,160,89,0.4)`, blur 20;
- center item солигдоход opacity/y transition `150ms`.

Text localization-ийг hard-code хийхээс илүү project localization-аас ав, гэхдээ
default Монгол label-ийг өөрчлөхгүй.

### Indicators

- bottom `8px`, desktop `16px` орчим;
- item бүрийн tap target `24 × 36`;
- inactive dot `6 × 6`, white opacity 40%;
- active indicator `20 × 6`, pill;
- active color `#C5A059`;
- gold glow opacity 60%, blur 12;
- transition reference `500ms`;
- олон item үед wrap/overflow-safe байна.

Controls group touch авах боловч бусад visual wrapper touch event авахгүй.

---

## 20. Opening choreography

Нэг cohesive sequence мэт харагдах ёстой:

| Time | Event |
|---:|---|
| `0ms` | stage mounted, curtains closed, backdrop fade эхэлнэ |
| `0–400ms` | backdrop opacity 0 → 1 |
| `250ms` | curtains нээгдэж эхэлнэ |
| `800ms` | spotlight, vignette асаж эхэлнэ |
| `950ms + distance×80ms` | poster entrance эхэлнэ |
| `1100ms` | CTA/indicator fade эхэлнэ |
| `1250ms` | curtain үндсэн хөдөлгөөн дуусна |
| `1500ms` орчим | spotlight fade дуусна |
| `1700ms` | entrance phase settled гэж үзэж болно |
| `5000ms interval` | autoplay next |

Repeated rebuild бүрт opening choreography дахин эхлэх ёсгүй. Widget feature screen-д
шинээр mount болсон үед эхэлнэ. State management rebuild animation reset хийхээс
хамгаал.

---

## 21. Reduce Motion

Flutter platform accessibility preference-ийг `MediaQuery.disableAnimationsOf`
эсвэл тухайн Flutter SDK-ийн албан ёсны equivalent API-аар шалга.

Reduce Motion идэвхтэй үед:

- curtain шууд open position-д;
- card 3D entrance choreography байхгүй;
- spotlight rotation байхгүй;
- root богино `~300ms` fade байж болно;
- user-controlled swipe/selection ажилласан хэвээр;
- autoplay-ийг product accessibility convention-той уялдуул; хамгийн аюулгүй нь
  disable эсвэл хөдөлгөөнийг маш зөөлөн болгох.

---

## 22. Accessibility semantics

- Carousel-д “Тайзан дээрх гаргалтууд” гэсэн semantic label өг.
- Card бүр title-аараа нэрлэгдэнэ.
- Center card нь button/link role-той байна.
- Side card label нь тухайн item-ийг center болгохыг ойлгомжтой илэрхийлнэ.
- Previous control: `Өмнөх гаргалт`.
- Next control: `Дараагийн гаргалт`.
- Indicator: `1-р гаргалт руу очих` маягийн label.
- Active item солигдоход title-ийг live announcement хийх боломжийг project-ийн
  accessibility convention-той нийцүүл.
- Decorative backdrop, curtain, spotlight, grain, frame-ийг semantics tree-ээс хас.
- Text contrast болон 44–48 logical pixel minimum interactive target хадгал.

---

## 23. Image loading ба fallback

- Center image хамгийн түрүүнд ачаална.
- Visible neighbor болон дараагийн боломжит neighbor-ийг preload хийнэ.
- Бүх hidden image-г нэг дор татаж memory/network үрэхгүй.
- Loading үед layout size өөрчлөгдөхгүй; aspect ratio үргэлж `3:4` reserve хийнэ.
- Image decode/error үед `from → to` diagonal gradient fallback харуулна.
- User-facing broken-image icon заавал гаргахгүй.
- Project cached-image dependency ашигладаг бол түүнийг reuse хий; шинэ package зөвхөн
  үнэхээр шаардлагатай бол нэм.

---

## 24. Performance requirements

- Backdrop, floor, curtain texture зэрэг static painter-уудыг animation frame бүр
  дахин тооцоолохгүй.
- `CustomPainter.shouldRepaint` зөвхөн input өөрчлөгдөхөд true байна.
- Static complex layer-уудыг `RepaintBoundary`-гаар тусгаарлахыг хэмжилттэй шийд.
- Noise texture deterministic/static байна.
- Blur болон blend layer-ийг mobile дээр хэт олон давхарлахгүй.
- Hidden poster-ууд touch event болон semantics авахгүй.
- Timer/controller/listener бүгд dispose хийгдэнэ.
- Jank-ийг Android/iOS profile mode дээр шалга.
- Low-end Android дээр opening болон swipe үеийн frame time-ийг онцгой шалга.

Mobile optimization reference:

- curtain grain-ийг mobile дээр нууж болно;
- spotlight blur `14`-өөс `8` болгоно;
- static gradient-ийг raster/cache хийх боломжийг ашиглана.

---

## 25. Backend болон Home integration

Одоогийн backend/database architecture-ийг хэвээр хадгална. Flutter нь database-д
шууд холбогдохгүй; HTTPS API хэрэглэнэ.

Integration flow:

```text
Home repository
  → fetch home sections
  → read HERO list
  → map API DTO to TheaterItem
  → pass items to TheaterStage
  → onItemSelected callback
  → project router opens series detail
```

Loading үед stage-тэй ижил өндөр reserve хийдэг skeleton/closed-curtain state
ашиглаж болно. Ингэснээр data ирэхэд Home content үсрэхгүй. Error үед Home-ийн
одоогийн error convention-ийг ашигла; Theater өөрөө API error UI эзэмшихгүй.

---

## 26. Implementation дараалал

AI agent дараах дарааллаар ажиллана:

1. Project architecture, theme, router, API model, existing dependencies шалгах.
2. `TheaterItem` adapter/model үүсгэх.
3. Root responsive stage geometry үүсгэх.
4. Static wall, floor, spotlight, vignette хийх.
5. Нэг static poster card хийх.
6. Layer stack-ийг animation-гүйгээр visual зөв болгох.
7. Carousel state болон circular offset хийх.
8. 3D card transform болон gestures хийх.
9. Curtain panels болон open animation хийх.
10. Valance болон gold frame хийх.
11. CTA, arrows, indicator хийх.
12. Opening choreography timing холбох.
13. Autoplay болон app lifecycle pause/resume хийх.
14. Reduce Motion болон semantics хийх.
15. Image preload/fallback болон performance optimization хийх.
16. Mobile/tablet/web visual comparison хийх.
17. Focused widget tests болон smoke validation хийх.

Visual layer зөв болоогүй байхад animation tune хийж цаг алдахгүй. Эхлээд static
final-open state-ийг reference-тэй тааруул, дараа нь choreography нэм.

---

## 27. Validation matrix

Дараах viewport/device төлөөлөл дээр шалга:

| Target | Гол шалгах зүйл |
|---|---|
| Small Android phone | 360px орчим өргөн, curtain peek, poster max width |
| Standard Android | swipe, performance, lifecycle resume |
| Small iPhone | SafeArea/notch, stage top alignment |
| Large iPhone | spacing, light cone, bottom controls |
| Tablet portrait | 180px posters, arrows, CTA |
| Tablet landscape | carousel spacing, max height |
| Flutter Web desktop | keyboard, hover pause, focus ring, 200px posters |

Data cases:

- 0 item → stage байхгүй;
- 1 item → arrow/indicator/autoplay байхгүй, tap ажиллана;
- 2 item → хоёр item нэг тал руу давхардахгүй;
- 3 item;
- 5+ item circular navigation;
- thumbnail байхгүй;
- image error;
- маш урт title;
- app background → foreground;
- reduced motion enabled.

---

## 28. Acceptance checklist — “яг одоогийн дизайн” гэж үзэх шалгуур

### Visual

- [ ] Тайз бүтэн өргөн, mobile/tablet/desktop өндөр зөв.
- [ ] Улаан судалтай хана төвдөө warm light wash-тай.
- [ ] Доод 30% модон perspective шал харагдана.
- [ ] Spotlight valance-ийн араас гарч төв poster дээр тусна.
- [ ] Хоёр хөшиг нээгдсэний дараа хажууд хэсэгчлэн үлдэнэ.
- [ ] Дээд valance дөрвөн swag нумтай.
- [ ] Алтан top beam, side columns, corners, bottom base бүгд байна.
- [ ] Center poster алтан glow-той, side poster-ууд dim.
- [ ] Poster aspect ratio 3:4, crop нь cover.
- [ ] Theater poster дээр status badge байхгүй.
- [ ] Vignette нүдийг төв рүү чиглүүлдэг ч poster-ийг хэт харанхуй болгохгүй.

### Motion

- [ ] Curtain delay/duration sequence зөв.
- [ ] Spotlight 800ms орчимд асна.
- [ ] Poster-ууд staggered spring entrance-тэй.
- [ ] User эрт interaction хийхэд үлдсэн entrance delay саад болохгүй.
- [ ] Center солигдоход coverflow smooth, илт jump байхгүй.
- [ ] Reduced Motion үед choreography алгасагдана.

### Interaction

- [ ] Swipe/drag threshold зөв.
- [ ] Center tap detail нээнэ.
- [ ] Side tap center болгоно.
- [ ] Drag-ийн дараа санамсаргүй navigation болохгүй.
- [ ] Desktop arrow, keyboard, focus ажиллана.
- [ ] Indicator tap ажиллана.
- [ ] Autoplay 5 секунд.
- [ ] Interaction/background үед autoplay pause хийнэ.

### Quality

- [ ] No layout shift during image loading.
- [ ] No timer/controller/listener leak.
- [ ] No repeated opening animation from ordinary rebuild.
- [ ] Android/iOS profile mode-д мэдэгдэхүйц jank байхгүй.
- [ ] Decorative layer semantics-ээс хасагдсан.
- [ ] Existing backend болон unrelated Home UI өөрчлөгдөөгүй.

---

## 29. AI agent-ийн тайлагнах формат

Implementation дуусахдаа дараахыг тусад нь тайлагна:

1. Үүсгэсэн/өөрчилсөн Flutter файлууд.
2. Ямар existing package/convention reuse хийсэн.
3. Ямар visual хэсгийг `CustomPainter`, SVG эсвэл asset-аар хийсэн.
4. Ямар tests/checks ажиллуулсан ба үр дүн.
5. Ямар device/viewport дээр smoke хийсэн.
6. Original React design-оос үлдсэн мэдэгдэхүйц зөрүү байгаа эсэх.
7. Backend/API contract-д өөрчлөлт орсон эсэх — default нь орохгүй.

“Implemented” гэж зөвхөн compile хийснээр дүгнэж болохгүй. Дээрх acceptance
checklist болон бодит device/simulator visual smoke-ийн үр дүнг хамт мэдээл.

---

## 30. Хийж болохгүй зүйлс

- React TSX/CSS-ийг Dart руу мөр мөрөөр механикаар орчуулах.
- Flutter app-аас PostgreSQL/Prisma database-д шууд холбогдох.
- Route `/series/:id`-г reusable widget дотор hard-code хийх.
- Mobile top inset-ийг бүх device дээр 80 гэж hard-code хийх.
- Static painter дээр frame бүр random noise үүсгэх.
- Бүх poster image-г эхлэхэд зэрэг download хийх.
- Curtain/spotlight дээр хэт олон live blur layer үүсгэж mobile jank гаргах.
- Reduce Motion preference үл тоох.
- Theater poster дээр status badge эсвэл шинэ metadata нэмэх.
- Original palette, timing, geometry-г зөвшөөрөлгүй өөрчлөх.
- Зөвхөн desktop дээр шалгаад mobile implementation дууссан гэж үзэх.

---

## 31. Эцсийн зорилго

Хэрэглэгч Flutter Home screen рүү ороход:

1. улаан хөшигтэй театрын тайз харагдана;
2. хөшиг нээгдэнэ;
3. spotlight асна;
4. manga poster-ууд 3D coverflow хэлбэрээр гарч ирнэ;
5. mobile хэрэглэгч swipe/tap, desktop хэрэглэгч arrow/keyboard ашиглана;
6. center poster дээр дарахад series detail нээгдэнэ;
7. бүх дүрслэл MangaWeb-ийн dark red, aged gold, warm spotlight aesthetic-ийг
   яг хадгална.

Энэ specification-ийг implementation-ийн source of truth болгон ашигла.
