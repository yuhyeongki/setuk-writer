# 세특 작성 도우미 (클라우드 버전)

로그인한 선생님마다 자기 스타일을 저장하고, 그 문체로 세특을 써 주는 웹앱입니다.
OpenAI API 키는 Vercel 서버에만 있고 브라우저에는 내려가지 않습니다.

```
index.html       화면 (로그인, 세특 쓰기, 일괄 작성, 스타일 학습, 설정)
api/gpt.js       로그인 확인 후 OpenAI 호출 (서버)
api/config.js    Supabase 공개 접속 정보 전달 (서버)
supabase.sql     테이블 + 본인 데이터만 보이게 하는 보안 규칙
```

## 1. Supabase 준비

1. Supabase에서 새 프로젝트를 만듭니다. (기존 프로젝트를 써도 됩니다.)
2. **SQL Editor**에 `supabase.sql` 내용을 붙여 넣고 **Run**합니다.
3. **Project Settings → API Keys**에서 아래 두 값을 복사해 둡니다.
   - Project URL → `SUPABASE_URL`
   - Publishable key (`sb_publishable_...`) → `SUPABASE_PUBLISHABLE_KEY`
   - Secret key는 필요 없습니다. 절대 넣지 마세요.
4. **Authentication → URL Configuration**
   - Site URL: Vercel 배포 주소 (예: `https://setuk.vercel.app`)
   - Redirect URLs에도 같은 주소를 추가합니다. (가입 확인, 비밀번호 재설정 메일 링크용)

### Google 로그인 켜기

1. Google Cloud Console → **API 및 서비스 → OAuth 동의 화면**을 만듭니다. (외부, 앱 이름과 이메일만 넣으면 됩니다.)
2. **사용자 인증 정보 → OAuth 클라이언트 ID 만들기** → 유형 **웹 애플리케이션**
   - 승인된 리디렉션 URI: `https://<프로젝트ID>.supabase.co/auth/v1/callback`
     (Supabase **Authentication → Sign In / Providers → Google** 화면에 정확한 주소가 나옵니다.)
3. 만들어진 **클라이언트 ID**와 **클라이언트 보안 비밀번호**를 Supabase의 Google 설정에 넣고 Enable합니다.

## 2. GitHub → Vercel 배포

1. 이 폴더를 GitHub 저장소로 올립니다.
2. Vercel에서 **Add New → Project**로 저장소를 가져옵니다. Framework Preset은 **Other**를 고릅니다.
3. **Environment Variables**에 다음을 넣습니다.

| 이름 | 값 | 필수 |
|---|---|---|
| `OPENAI_API_KEY` | OpenAI API 키 | ✅ |
| `SUPABASE_URL` | 위에서 복사한 URL | ✅ |
| `SUPABASE_PUBLISHABLE_KEY` | 위에서 복사한 publishable key | ✅ |
| `OPENAI_MODEL` | 예: `gpt-4.1` (비우면 gpt-4.1) | |

4. **Deploy**를 누릅니다. 환경변수를 나중에 바꾸면 **Redeploy**해야 적용됩니다.

## 3. 가입 승인 (중요)

API 요금은 선생님 키로 나갑니다. 그래서 가입한 사람은 관리자가 승인해야만 세특 생성을 쓸 수 있습니다.

1. `supabase.sql` 맨 아래 줄의 `여기에_선생님_이메일@gmail.com`을 선생님 이메일로 바꿔서 실행합니다.
   (이미 실행했다면 SQL Editor에서 아래 한 줄만 실행해도 됩니다.)
   ```sql
   insert into public.admins (email) values ('선생님이메일@gmail.com') on conflict do nothing;
   ```
2. 선생님이 그 이메일로 로그인하면 **관리** 탭이 보입니다.
3. 다른 사람이 가입하면 '승인 대기' 화면이 뜨고, 관리 탭의 **대기** 목록에 나타납니다. **승인**을 누르면 바로 사용할 수 있습니다.

관리자를 더 두려면 `admins` 테이블에 이메일을 추가하면 됩니다.
OpenAI 대시보드의 **Limits**에서 월 사용 한도도 정해 두면 안전합니다.

## 4. 처음 사용

1. 배포 주소에 들어가 회원가입 → 확인 메일의 링크 클릭 → 로그인
2. **스타일 학습** 탭: '받은 자료 → 쓴 세특' 짝을 넣고 분석 → 저장
   - 엑셀/CSV: A열 자료, B열 세특 (첫 줄은 제목)
   - 직접 입력: `[자료]` … `[세특]` … 형식, 학생 사이는 `---`
3. **세특 쓰기** 또는 **일괄 작성**(CSV: `번호, 자료`)

예전 단일 파일 버전에서 '스타일 내보내기'한 JSON이 있으면 **설정 → 스타일 가져오기**로 옮길 수 있습니다.

## 작성 영역

화면 위 **작성 영역**에서 교과 세특 / 자율활동 / 동아리활동 / 진로활동 / 행동특성 및 종합의견을 고릅니다.
스타일은 영역마다 따로 학습·저장되고, 세특 쓰기·일괄 작성·스타일 학습 탭 모두 지금 고른 영역 기준으로 동작합니다.
(기존 Supabase를 쓰고 있다면 `supabase.sql`의 6번을 한 번 실행해야 합니다.)

## 데이터 저장 위치

- 스타일 가이드, 예시 세특, 금지어 목록 → Supabase (계정마다 분리, 본인만 접근 가능)
- 학생 자료와 생성된 세특 → 저장하지 않음 (생성할 때 OpenAI로만 전달)
- 학생 이름 대신 번호나 가명을 쓰는 것을 권장합니다.
