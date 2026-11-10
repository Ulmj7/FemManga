# API Integration Agent Guide — Complete Reference

> **Purpose:** Give an AI coding agent the exact supplied API documentation for connecting the existing client/application to backend endpoints. The original document appears in full below, with no response examples, descriptions, wording, or error bodies intentionally omitted or summarized.

## Agent instructions

1. Inspect the existing repository first to understand the actual framework, architecture, HTTP client, auth/token handling, DTO/model conventions, navigation, UI and tests. Integrate into the existing patterns; do not replace unrelated functionality.
2. Treat the **Complete original API reference** below as the source of truth for documented HTTP methods, paths, parameters, auth requirements, request JSON, success/error examples, and Mongolian-language notes. Preserve its exact meanings. Do not invent undocumented backend endpoints, request fields, response fields, base URLs, Socket.IO events, or authentication/refresh endpoints.
3. Implement only the features relevant to the current app/screens, but review **all** documented endpoints before planning. Use environment/configuration for the base URL. Never hardcode real credentials or tokens.
4. Use Bearer access tokens wherever required; attach tokens to optional-auth requests when signed in. If existing refresh logic exists, coordinate 401 recovery with it and retry at most once where appropriate; do not assume a refresh endpoint exists.
5. Parse the documented response **shape per endpoint**: some return a bare array, others `{status, data}`, and 204 responses have **no JSON body**. Do not assume a universal success wrapper.
6. Handle 400 validation errors, 401 authentication errors, 403 entitlement/permission errors, 404 missing content, 409 conflicts, 429 rate limiting, and 503 feature unavailability where documented. Surface helpful, safe error messages; avoid leaking access tokens to logs.
7. Support pagination using `nextCursor` and stop on `null`; avoid duplicate submissions on non-idempotent writes/toggles. For reading progress, send **actual** progress rather than 100 just because an episode was opened.
8. For audio, obey the feature flag, nullable audio value, expiring playback URL, volume/loop settings, and separate metrics endpoint. Chat message history via HTTP is **not** equivalent to realtime Socket.IO; request the actual socket contract if unavailable.
9. Preserve special URL resolution notes (notably chat thumbnail `/images/...` URLs use the **web frontend origin**, not API origin). Never assume a relative URL is relative to the API server.
10. Implement typed request/response handling where practical, loading/empty/error states, integration tests or mocks, and clear validation of implemented behavior. Report any documentation gaps instead of guessing.
11. At completion, provide: implemented files/features; which endpoints are wired; test outcomes; unresolved backend or product questions; and any required configuration.

## Endpoint inventory

| Method | Path |
|---|---|
| `GET` | `/api/user/history` |
| `POST` | `/api/user/history` |
| `POST` | `/api/user/sync/history` |
| `GET` | `/api/episodes/audio-config` |
| `GET` | `/api/episodes/{id}/audio` |
| `POST` | `/api/episodes/{id}/audio/metrics` |
| `GET` | `/api/comments` |
| `POST` | `/api/comments` |
| `GET` | `/api/comments/{parentId}/replies` |
| `PATCH` | `/api/comments/{id}` |
| `DELETE` | `/api/comments/{id}` |
| `POST` | `/api/comments/{id}/reactions/heart` |
| `GET` | `/api/chat/series` |
| `GET` | `/api/chat/series/{seriesId}` |
| `GET` | `/api/chat/series/{seriesId}/messages` |
| `POST` | `/api/chat/series/{seriesId}/messages` |
| `DELETE` | `/api/chat/messages/{id}` |

## Complete original API reference (verbatim)

The fenced text below is the **entire source attachment**, preserved as supplied, including repeated response/error schemas, labels, Mongolian descriptions, and examples. It is deliberately **not abbreviated**. Formatting and content inside the fence should be interpreted as Swagger documentation text, not runnable code.

~~~~text

GET
/api/user/history
Уншсан түүх авах

GET нь уншсан түүхийн шууд array. POST-д episodeId эсвэл seriesId+number, мөн progress (0–100) илгээнэ. progress нь бодитоор уншсан явц байна; бүлэг нээх төдийд 100 илгээхгүй. Token-гүй үед guest cookie identity хэрэглэдэг тул Flutter-д нэвтэрсэн хэрэглэгчийн token илгээхийг зөвлөе.

Bearer accessToken шаардлагатай.
Parameters
Try it out

No parameters
Responses
Code	Description	Links
200	

History
	No links
POST
/api/user/history
Уншилтын progress хадгалах

GET нь уншсан түүхийн шууд array. POST-д episodeId эсвэл seriesId+number, мөн progress (0–100) илгээнэ. progress нь бодитоор уншсан явц байна; бүлэг нээх төдийд 100 илгээхгүй. Token-гүй үед guest cookie identity хэрэглэдэг тул Flutter-д нэвтэрсэн хэрэглэгчийн token илгээхийг зөвлөе.

Bearer token сонголттой; контентын эрхэд нөлөөлнө.
Parameters
Try it out

No parameters
Request body

    Example Value
    Schema

{
  "episodeId": "11111111-1111-4111-8111-111111111111",
  "progress": 45
}

Responses
Code	Description	Links
200	

History updated
	No links
400	

Буруу хүсэлт
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
POST
/api/user/sync/history
Олон уншилтын түүх синк хийх

Нэг хүсэлтэд 1–50 мөр. Мөр бүр episodeId эсвэл seriesId+number агуулна; readAt, progress сонголттой. Хариу { message: "History synchronized" }.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out

No parameters
Request body

    Example Value
    Schema

{
  "items": [
    {
      "episodeId": "11111111-1111-4111-8111-111111111111",
      "progress": 45,
      "readAt": "2026-10-15T08:00:00Z"
    }
  ]
}

Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "message": "string"
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
Reader audio

Reader background audio болон хэмжилт.
GET
/api/episodes/audio-config
Public reader audio feature flag

Reader нээхэд аудио идэвхтэй эсэхийг шалгана. Хариу { status: "success", data: { enabled: boolean } }. enabled=false бол аудио удирдлага харуулахгүй.

Bearer accessToken шаардлагагүй.
Parameters
Try it out

No parameters
Responses
Code	Description	Links
200	

Runtime AUDIO_ENABLED value; no-store
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "enabled": true
  }
}

	No links
GET
/api/episodes/{id}/audio
Shared Web/Flutter background audio playback

Бүлгийн аудиог авна. Хариу { status: "success", data: { audio: object|null } }. audio=null бол аудиогүй эсвэл боломж унтраалттай. playbackUrl хамгийн ихдээ 5 минут хүчинтэй; expiresAt-аас өмнө шаардлагатай үед дахин авна. loop, defaultVolume-г хэрэглэнэ.

Bearer token сонголттой; контентын эрхэд нөлөөлнө.
Parameters
Try it out
Name	Description
id *
string($uuid)
(path)
	
Responses
Code	Description	Links
200	

audio is null when absent or feature disabled; URL valid up to 5 minutes
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "audio": {
      "assetId": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
      "version": 0,
      "durationSeconds": 0,
      "sizeBytes": 0,
      "mimeType": "audio/mpeg",
      "loop": true,
      "defaultVolume": 1,
      "playbackUrl": "string",
      "expiresAt": "2026-10-23T19:04:11.504Z"
    }
  }
}

	No links
400	

Invalid file or input
	No links
401	

Sign in required
	No links
403	

Series ownership, premium or age gate denied
	No links
404	

Not found or unpublished
	No links
409	

Not READY, expired session or revision conflict
	No links
429	

Rate limited
	No links
503	

Audio disabled or unavailable
	No links
POST
/api/episodes/{id}/audio/metrics
Аудио тоглуулалтын хэмжилт

playback-start, buffering эсвэл playback-error event илгээнэ. Энэ нь тоглуулах URL авах API биш. Хариу 204, body-гүй.

Нэвтрэлт шаардлагагүй.
Parameters
Try it out
Name	Description
id *
string($uuid)
(path)
	
Request body

    Example Value
    Schema

{
  "event": "playback-start",
  "durationMs": 120000
}

Responses
Code	Description	Links
204	

Амжилттай. Хариуны body хоосон; JSON parse хийхгүй.
	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
Comments

Манга/бүлгийн сэтгэгдэл, хариу, heart reaction.
GET
/api/comments
Манга/бүлгийн сэтгэгдэл авах

targetType болон targetId шаардлагатай. data.comments нь жагсаалт, data.nextCursor нь дараагийн хүсэлтийн cursor; null бол төгсгөл. Token илгээвэл hasHearted нь өөрийн төлөвийг харуулна.

Token сонголттой. Нэвтэрсэн хэрэглэгчийн төлөв авах бол Bearer access token илгээнэ.
Parameters
Try it out
Name	Description
targetType *
string
(query)
	

Available values : SERIES, EPISODE
targetId *
string
(query)
	
cursor
string
(query)
	
limit
integer
(query)
	

Default value : 20
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "comments": [
      {
        "id": "string",
        "content": "string",
        "targetType": "SERIES",
        "targetId": "string",
        "parentId": "string",
        "user": {
          "additionalProp1": {}
        },
        "reactionCount": 0,
        "hasHearted": true,
        "createdAt": "2026-10-23T19:04:11.509Z"
      }
    ],
    "nextCursor": "string"
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
POST
/api/comments
Сэтгэгдэл эсвэл хариу бичих

Шинэ сэтгэгдэлд content, targetType, targetId илгээнэ. Хариу бичихэд parentId нэмнэ; replyToUserId сонголттой. data нь үүссэн сэтгэгдэл.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out

No parameters
Request body

    Example Value
    Schema

{
  "content": "Сонирхолтой бүлэг байна!",
  "targetType": "EPISODE",
  "targetId": "11111111-1111-4111-8111-111111111111"
}

Responses
Code	Description	Links
201	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "id": "string",
    "content": "string",
    "targetType": "SERIES",
    "targetId": "string",
    "parentId": "string",
    "user": {
      "additionalProp1": {}
    },
    "reactionCount": 0,
    "hasHearted": true,
    "createdAt": "2026-10-23T19:04:11.512Z"
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
GET
/api/comments/{parentId}/replies
Сэтгэгдлийн хариунууд авах

data.replies болон data.nextCursor буцна. nextCursor=null бол дараагийн хуудас байхгүй.

Token сонголттой. Нэвтэрсэн хэрэглэгчийн төлөв авах бол Bearer access token илгээнэ.
Parameters
Try it out
Name	Description
parentId *
string
(path)
	
cursor
string
(query)
	
limit
integer
(query)
	

Default value : 20
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "replies": [
      {
        "id": "string",
        "content": "string",
        "targetType": "SERIES",
        "targetId": "string",
        "parentId": "string",
        "user": {
          "additionalProp1": {}
        },
        "reactionCount": 0,
        "hasHearted": true,
        "createdAt": "2026-10-23T19:04:11.514Z"
      }
    ],
    "nextCursor": "string"
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
PATCH
/api/comments/{id}
Өөрийн сэтгэгдэл засах

Зөвхөн өөрийн сэтгэгдлийн content-г өөрчилнө. data нь шинэчилсэн сэтгэгдэл.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
id *
string
(path)
	
Request body

    Example Value
    Schema

{
  "content": "Сонирхолтой бүлэг байна!"
}

Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "id": "string",
    "content": "string",
    "targetType": "SERIES",
    "targetId": "string",
    "parentId": "string",
    "user": {
      "additionalProp1": {}
    },
    "reactionCount": 0,
    "hasHearted": true,
    "createdAt": "2026-10-23T19:04:11.517Z"
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
DELETE
/api/comments/{id}
Сэтгэгдэл устгах

Хэрэглэгч өөрийн сэтгэгдлийг устгана. Хариутай эх сэтгэгдэл нь хэлхээг хадгалахын тулд soft delete болж болно. 204 body-гүй.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
id *
string
(path)
	
Responses
Code	Description	Links
204	

Амжилттай. Хариуны body хоосон; JSON parse хийхгүй.
	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
POST
/api/comments/{id}/reactions/heart
Heart reaction toggle хийх

Дарсан бол арилгана, дараагүй бол нэмнэ. Хүсэлтийг автоматаар давтахад төлөв дахин солигдохыг анхаарна. data-д commentId, targetId, parentId, reactionCount, hasHearted буцна.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
id *
string
(path)
	
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "additionalProp1": {}
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Энэ үйлдлийг хийх эрхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Сэтгэгдэл эсвэл зорилтот контент олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
Community

Нэгдсэн болон манганы чат; premium/staff эрхтэй.
GET
/api/chat/series
Чатын өрөөнүүд авах

Чат идэвхтэй, хэрэглэгч premium эсвэл staff эрхтэй байх шаардлагатай. data нь өрөөнүүдийн array. Нэгдсэн өрөөний id=global. thumbnail нь /images/... гэсэн relative URL байвал Web frontend origin-оор бүтэн URL болгоно; API origin-оор биш.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out

No parameters
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": [
    {
      "additionalProp1": {}
    }
  ]
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Premium/staff эрхгүй эсвэл үйлдэл зөвшөөрөгдөхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Өрөө эсвэл мессеж олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
503	

Чат түр хаалттай (CHAT_DISABLED)
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
GET
/api/chat/series/{seriesId}
Чатын өрөөний мэдээлэл

Чат идэвхтэй, хэрэглэгч premium эсвэл staff эрхтэй байх шаардлагатай. data нь өрөөний мэдээлэл ба memberCount. seriesId=global ашиглан нэгдсэн чатыг авна.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
seriesId *
string
(path)
	
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "additionalProp1": {}
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Premium/staff эрхгүй эсвэл үйлдэл зөвшөөрөгдөхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Өрөө эсвэл мессеж олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
503	

Чат түр хаалттай (CHAT_DISABLED)
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
GET
/api/chat/series/{seriesId}/messages
Чатын мессежийн түүх

Чат идэвхтэй, хэрэглэгч premium эсвэл staff эрхтэй байх шаардлагатай. data.messages, data.nextCursor буцна. nextCursor=null бол төгсгөл. Realtime шинэ мессеж авахад Socket.IO холболт тусад нь шаардлагатай.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
seriesId *
string
(path)
	
cursor
string($uuid)
(query)
	
limit
integer
(query)
	

Default value : 30
Responses
Code	Description	Links
200	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "messages": [
      {
        "id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
        "content": "string",
        "createdAt": "2026-10-23T19:04:11.530Z",
        "user": {
          "additionalProp1": {}
        },
        "replyTo": {
          "additionalProp1": {}
        }
      }
    ],
    "nextCursor": "string"
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Premium/staff эрхгүй эсвэл үйлдэл зөвшөөрөгдөхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Өрөө эсвэл мессеж олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
503	

Чат түр хаалттай (CHAT_DISABLED)
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
POST
/api/chat/series/{seriesId}/messages
Чатад мессеж илгээх

Чат идэвхтэй, хэрэглэгч premium эсвэл staff эрхтэй байх шаардлагатай. content нь 1–500 тэмдэгт. Хариулах бол replyToId илгээнэ. data нь хадгалсан мессеж. POST-ийг давтан илгээвэл давхар мессеж үүсч болно.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
seriesId *
string
(path)
	
Request body

    Example Value
    Schema

{
  "content": "Сайн уу!"
}

Responses
Code	Description	Links
201	

Амжилттай хариу. Доорх schema-г харна уу.
Media type
Controls Accept header.

    Example Value
    Schema

{
  "status": "success",
  "data": {
    "id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "content": "string",
    "createdAt": "2026-10-23T19:04:11.533Z",
    "user": {
      "additionalProp1": {}
    },
    "replyTo": {
      "additionalProp1": {}
    }
  }
}

	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Premium/staff эрхгүй эсвэл үйлдэл зөвшөөрөгдөхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Өрөө эсвэл мессеж олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
503	

Чат түр хаалттай (CHAT_DISABLED)
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
DELETE
/api/chat/messages/{id}
Өөрийн чат мессеж устгах

Чат идэвхтэй, хэрэглэгч premium эсвэл staff эрхтэй байх шаардлагатай. Өөрийн мессежийг устгана; админд нэмэлт эрх бий. 204 body-гүй.

Нэвтрэлт шаардлагатай. Authorize-д accessToken оруулна.
Parameters
Try it out
Name	Description
id *
string($uuid)
(path)
	
Responses
Code	Description	Links
204	

Амжилттай. Хариуны body хоосон; JSON parse хийхгүй.
	No links
400	

Параметр эсвэл body буруу. message-г хэрэглэгчид харуулна.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
401	

Access token байхгүй эсвэл хүчингүй. Mobile refresh хийж, хүсэлтийг нэг удаа давтана.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
403	

Premium/staff эрхгүй эсвэл үйлдэл зөвшөөрөгдөхгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
404	

Өрөө эсвэл мессеж олдсонгүй
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
429	

Хүсэлт хэт олон. Түр хүлээгээд дахин оролдоно.
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}

	No links
503	

Чат түр хаалттай (CHAT_DISABLED)
Media type

    Example Value
    Schema

{
  "status": "error",
  "message": "string",
  "code": "string",
  "details": {
    "additionalProp1": {}
  }
}
~~~~
