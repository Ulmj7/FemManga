# Doll’s Manga — UI Token Template

## 1. Core Color Tokens

| Role           | Semantic Token  | Value               | Usage                           |
| -------------- | --------------- | ------------------- | ------------------------------- |
| Brand          | `primary`       | `#C5A059`           | CTA, icon, active state, accent |
| Brand Hover    | `primary-hover` | `#D4B06A`           | Hover                           |
| Brand Dark     | `primary-dark`  | `#A68546`           | Pressed / darker accent         |
| Background     | `bg`            | `#020617`           | App / page үндсэн background    |
| Reel Background | `reel-bg`      | `#050508`           | Reel canvas, footer, blended Reel tab bar |
| Surface        | `surface`       | `#0F172A`           | Card, navbar, sheet             |
| Surface Raised | `surface-2`     | `#1E293B`           | Elevated card / secondary layer |
| Text Primary   | `text`          | `#F8FAFC`           | Heading, primary content        |
| Text Secondary | `muted`         | `#8B9AB0`           | Metadata, secondary text and icons. 7.1:1 on `bg`, 6.3:1 on `surface`, 5.1:1 on `surface-2` (AA) |
| Border         | `border`        | `rgba(51,65,85,.4)` | Divider, outline                |
| Border Strong  | `outline`       | `#64748B`           | Input and button outlines. Never use for text: it is 4.2:1 on `bg` |
| Success        | `success`       | `#10B981`           | Success / completed             |
| Warning        | `warning`       | `#F59E0B`           | Warning / pending               |
| Danger         | `danger`        | `#EF4444`           | Error / delete                  |

---

## 2. Color Hierarchy

```text
Page
└── bg               #020617
    └── surface      #0F172A
        └── surface-2 #1E293B

Primary text  → #F8FAFC
Muted text    → #64748B
Accent        → #C5A059
Border        → rgba(51,65,85,.4)
```

### Semantic token usage

Шинэ UI дээр shade-based token ашиглахгүй.

```text
bg-bg
bg-surface
bg-surface-2

text-text
text-muted
text-primary

bg-primary
border-border
```

### Deprecated token

```text
❌ primary-500
❌ background-900
❌ text-400
❌ card
```

Оронд нь:

```text
primary-500
→ primary

background-900
→ bg

text-400
→ muted / text

card
→ surface + border + radius + elevation
```

---

# 3. Typography

## Font Family

```css
--font-sans:
  "Noto Sans",
  "Inter",
  "Segoe UI",
  "Arial Unicode MS",
  sans-serif;
```

Одоогийн `serif` token нь `sans`-тай ижил font stack ашиглаж байгаа тул UI component дээр тусдаа serif font гэж үзэхгүй.

---

## Font Size

| Token  |   Size | Usage                  |
| ------ | -----: | ---------------------- |
| `2xs`  | `10px` | Label, badge           |
| `xs`   | `12px` | Metadata               |
| `sm`   | `14px` | Secondary / small body |
| `base` | `16px` | Main body              |
| `lg`   | `18px` | Card title             |
| `xl`   | `20px` | Section title          |
| `2xl`  | `24px` | Page heading           |
| `3xl`  | `30px` | Hero heading           |
| `4xl`  | `36px` | Large desktop heading  |

### Recommended hierarchy

```text
Page title
24–30px / 700

Section title
18–20px / 700

Card title
14–16px / 600

Body
14–16px / 400–500

Metadata
12px / 400–500

Label
10px / 600–700
```

---

## Font Weight

| Token      | Value |
| ---------- | ----: |
| `medium`   | `500` |
| `semibold` | `600` |
| `bold`     | `700` |
| `black`    | `900` |

---

# 4. Radius

| Token      |  Value | Usage                 |
| ---------- | -----: | --------------------- |
| `lg`       |  `8px` | Small element         |
| `xl`       | `12px` | Badge / small control |
| `2xl`      | `16px` | Button / input        |
| `3xl`      | `24px` | Card / modal          |
| `adaptive` | `24px` | Main responsive card  |

### Default radius

```text
Button  → 16px
Input   → 16px
Card    → 24px
Modal   → 24px
Chip    → 8–12px
Poster  → 12–16px
```

---

# 5. Spacing System

```text
4px   → micro
8px   → xs
12px  → sm
16px  → md
20px  → lg
24px  → xl
32px  → 2xl
40px  → 3xl
48px  → 4xl
64px  → section
```

### Common Layout

```text
Mobile page padding
16px

Desktop page padding
32px

Card inner padding
16–24px

Element gap
8px

Component gap
12–16px

Section gap
24–32px

Major section gap
40–48px
```

---

# 6. Elevation

## `soft`

Basic content card.

```text
Low contrast shadow
No glow
```

## `premium`

Modal болон important elevated card.

```text
Stronger depth
Dark soft shadow
Clean edge
```

## `glow`

Зөвхөн brand emphasis-д хэрэглэнэ.

```text
Gold glow
#C5A059 based
Low opacity
```

### Rule

Gold glow-ийг бүх card болон component дээр ашиглахгүй.

Gold өнгө нь:

* CTA
* Active state
* Selected state
* Important icon
* Premium highlight

зэрэг visual hierarchy үүсгэхэд ашиглагдана.

---

# 7. Motion

| Token  | Duration |
| ------ | -------: |
| `fast` |  `150ms` |
| `base` |  `300ms` |
| `slow` |  `500ms` |

### Recommended Usage

```text
Hover
150ms

Button press
150ms

Dropdown
300ms

Modal
300ms

Page section
300–500ms
```

### Button Press

```css
transform: scale(0.95);
```

Хэт их animation, floating болон glowing effect ашиглахгүй.

---

# 8. Layer / Z-index

| Layer     | Z-index |
| --------- | ------: |
| `content` |     `0` |
| `sticky`  |    `30` |
| `nav`     |    `40` |
| `overlay` |    `50` |
| `modal`   |    `60` |
| `toast`   |    `70` |

Шинэ component дээр дурын:

```text
z-[999]
z-[9999]
```

зэрэг утга шинээр үүсгэхгүй.

---

# 9. Standard Component Recipes

## Primary Button

```text
Height
~44px

Padding
12px 24px

Radius
16px

Background
primary

Text
#020617

Font
14px / 900

Hover
primary-hover

Pressed
primary-dark
scale(0.95)

Transition
150ms
```

---

## Secondary Button

```text
Background
surface-2

Border
border

Text
text

Hover
surface-2
+
subtle primary border
```

---

## Input

```text
Height
44–48px

Padding
12px 20px

Radius
16px

Background
surface

Border
border

Text
text

Placeholder
muted

Focus
primary border
+
subtle gold ring
```

---

## Label

Labels, captions, table heads and tags are body text one step smaller. They are
not tracked capitals.

```text
Font size
12px (never below 11px)

Weight
600–700

Transform
none (sentence case)

Letter spacing
0

Color
muted, or primary when it marks the active item
```

---

## Navigation Link

```text
Padding
12px 16px

Radius
16px

Default
text-muted

Hover
text-text

Active
primary tinted surface
+
text-primary
```

---

# 10. Card Template

Одоогийн `card` нэр global token биш тул шинэ component дээр semantic recipe ашиглана.

```text
Background
surface

Border
1px border

Radius
24px

Padding
16–24px

Shadow
soft

Primary text
text

Secondary text
muted
```

### Premium Card

```text
surface / transparent dark surface
+
backdrop blur
+
premium shadow
+
very subtle border
```

Бүх card-ийг `glass-card` болгохгүй.

---

# 11. Glass Card

```text
Background
semi-transparent dark surface

Backdrop
blur-xl

Border
subtle border

Radius
24px

Shadow
premium
```

Glass effect-ийг дараах component дээр голчлон ашиглана:

* Modal
* Floating navigation
* Overlay
* Poster overlay
* Special information panel

---

# 12. Poster / Manga Card

## Base

```text
Poster ratio
~2:3

Poster radius
12–16px

Image
full bleed

Title
14–16px / 600

Metadata
12px / muted

Card gap
8–12px
```

---

## Status Chip

```text
Position
top-left

Mobile offset
8px

Desktop offset
10px

Mobile height
~18px

Desktop height
~20px

Background
black / 25–35%

Border
white / 8%

Text
10–12px

Shadow
minimal
```

Status chip нь poster дээр тусдаа sticker шиг биш, зурагтайгаа ууссан байдлаар харагдана.

---

# 13. Responsive Tokens

| Breakpoint |      Width |
| ---------- | ---------: |
| Mobile     |    Default |
| `sm`       |  `≥ 640px` |
| `md`       |  `≥ 768px` |
| `lg`       | `≥ 1024px` |
| `xl`       | `≥ 1280px` |

---

## Main Container

```css
max-width: 1280px;
margin-inline: auto;
```

---

## Page Padding

```text
Mobile
16px

Tablet
20–24px

Desktop
32px
```

---

## Navigation

```text
< 768px
→ Mobile bottom navigation

≥ 768px
→ Desktop navigation
```

---

# 14. Component State System

Interactive component бүр дараах state-уудтай байна.

```text
Default
Hover
Pressed
Focus
Disabled
Loading
Error
Success
```

### Primary Component State

```text
Default
primary

Hover
primary-hover

Pressed
primary-dark
+
scale(0.95)

Disabled
muted
+
40–50% opacity

Focus
primary ring
```

---

# 15. UI Token Usage Rules

1. Component дотор шууд HEX color аль болох бичихгүй.
2. Semantic token ашиглана.
3. `primary` нь accent өнгө болохоос бүх component-ийн үндсэн өнгө биш.
4. Surface hierarchy `2–3` layer-ээс хэтрэхгүй.
5. Text hierarchy үндсэндээ `text` болон `muted` байна.
6. Radius-ийн үндсэн хэмжээ `12px`, `16px`, `24px`.
7. Gold glow зөвхөн important element дээр ашиглана.
8. Mobile-first layout баримтална.
9. Шаардлагагүй card grid үүсгэхгүй.
10. Нэг component нэг тодорхой visual hierarchy-тай байна.
11. Deprecated shade token-уудыг шинэ UI дээр ашиглахгүй.
12. Global token-гүй styling-ийг component бүр дээр шинээр зохиохгүй.

---

# 16. Token Drift

## Undefined / Legacy Tokens

Одоогийн source дээр дараах нэрүүд ашиглагдсан боловч үндсэн semantic token system-тэй зөрчилтэй.

```text
primary-500
background-900
text-400
card
```

### Migration

```text
primary-500
→ primary

background-900
→ bg

text-400
→ muted / text

card
→ surface + border + radius + elevation
```

---

# 17. Theme Status

Одоогийн:

```text
ThemeContext
light ↔ dark
```

class switching байгаа боловч light theme-ийн бүрэн token override байхгүй.

Иймээс одоогийн design system-ийг:

```text
Dark Theme Only
```

гэж үзнэ.

Light theme нэвтрүүлэх үед зөвхөн component style өөрчлөх бус semantic token-уудыг theme бүрээр override хийх шаардлагатай.

---

# 18. Design Language

Doll’s Manga UI-ийн үндсэн visual language:

> **Near-black canvas + layered navy surfaces + warm antique-gold accent + white primary typography + restrained rounded premium components + mobile-first layout.**

---

# 19. Source of Truth

Үндсэн token source:

```text
client/src/index.css
```

Component recipe:

```text
client/src/index.css
```

Responsive navigation:

```text
client/src/components/reader/BottomNav.tsx
client/src/components/reader/TopNav.tsx
```

Theme state:

```text
client/src/context/ThemeContext.tsx
```

---

# 20. Recommended Token Principle

Шинэ UI хийх үед хамгийн түрүүнд дараах semantic token-уудыг ашиглана.

```text
bg-bg
bg-surface
bg-surface-2

text-text
text-muted
text-primary

bg-primary

border-border
```

Эдгээрийг Doll’s Manga website болон mobile app-ийн UI-ийн **single source of truth** болгон баримтална.
