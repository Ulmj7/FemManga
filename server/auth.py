from collections import OrderedDict
from datetime import UTC, datetime
from hashlib import pbkdf2_hmac, sha256
from hmac import compare_digest
from secrets import token_hex, token_urlsafe
from threading import Lock
from time import monotonic, time
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from storage import Login, User, engine, iso_now

router = APIRouter(prefix="/api/auth/mobile")
bearer = HTTPBearer(auto_error=False)
ACCESS_SECONDS = 900
REFRESH_SECONDS = 14 * 86400
attempts = OrderedDict()
attempt_lock = Lock()


def limit_auth(request: Request):
    address = request.client.host if request.client else "local"
    with attempt_lock:
        now = monotonic()
        started, hits = attempts.get(address, (now, 0))
        if now - started >= 60:
            started, hits = now, 0
        if hits >= 30:
            raise HTTPException(429, "Too many sign-in attempts. Try again in a minute.")
        attempts[address] = (started, hits + 1)
        attempts.move_to_end(address)
        if len(attempts) > 1024:
            attempts.popitem(last=False)


def hash_password(password, salt=None):
    salt = salt or token_hex(16)
    digest = pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt), 600_000)
    return f"{salt}:{digest.hex()}"


def digest(token):
    return sha256(token.encode()).hexdigest()


def new_user(email, name, password, role):
    return User(id=str(uuid4()), email=email.strip().casefold(), name=name.strip(),
                name_key=name.strip().casefold(), password_hash=hash_password(password), role=role,
                created_at=iso_now())


def sees_adult(user):
    """Signed-out visitors and readers Admin has not approved never receive 18+ manhwa."""
    return user is not None and (user.role == "ADMIN" or bool(user.adult))


def serialize(user):
    return {"id": user.id, "email": user.email, "name": user.name,
            "role": user.role, "createdAt": user.created_at, "adult": sees_adult(user)}


def issue(db, user):
    access, refresh = token_urlsafe(32), token_urlsafe(32)
    now = int(time())
    refresh_until = now + REFRESH_SECONDS
    db.add(Login(access_hash=digest(access), refresh_hash=digest(refresh),
                 user_id=user.id, access_until=now + ACCESS_SECONDS,
                 refresh_until=refresh_until))
    result = {"user": serialize(user), "accessToken": access, "refreshToken": refresh,
              "accessExpiresIn": ACCESS_SECONDS,
              "refreshExpiresAt": datetime.fromtimestamp(refresh_until, UTC).isoformat()}
    db.commit()
    return result


def optional_user(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)):
    if credentials is None:
        return None
    with Session(engine) as db:
        user = db.scalar(select(User).join(Login).where(
            Login.access_hash == digest(credentials.credentials),
            Login.access_until > int(time()),
        ))
        if user:
            return user
    raise HTTPException(401, "Sign in again.")


def current_user(user: User | None = Depends(optional_user)):
    if user is None:
        raise HTTPException(401, "Sign in again.")
    return user


def admin_user(user: User = Depends(current_user)):
    if user.role != "ADMIN":
        raise HTTPException(403, "An administrator account is required.")
    return user


class SignIn(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)


class SignUp(SignIn):
    name: str = Field(min_length=2, max_length=50)


class Refresh(BaseModel):
    refreshToken: str = Field(min_length=1, max_length=128)


@router.post("/signin", dependencies=[Depends(limit_auth)])
def signin(body: SignIn):
    with Session(engine) as db:
        user = db.scalar(select(User).where(User.email == body.email.strip().casefold()))
        stored = user.password_hash if user else "0" * 32 + ":" + "0" * 64
        if not compare_digest(hash_password(body.password, stored.split(":")[0]), stored) or user is None:
            raise HTTPException(401, "Incorrect email or password.")
        return issue(db, user)


@router.post("/signup", status_code=201, dependencies=[Depends(limit_auth)])
def signup(body: SignUp):
    if "@" not in body.email or len(body.name.strip()) < 2 or len(body.password) < 8:
        raise HTTPException(400, "Enter a name, email, and password of at least 8 characters.")
    with Session(engine) as db:
        user = new_user(body.email, body.name, body.password, "USER")
        db.add(user)
        try:
            db.flush()
            return issue(db, user)
        except IntegrityError as error:
            raise HTTPException(409, "That email is already registered.") from error


@router.get("/me")
def me(user: User = Depends(current_user)):
    return serialize(user)


@router.post("/refresh")
def refresh(body: Refresh):
    with Session(engine) as db:
        login = db.execute(delete(Login).where(
            Login.refresh_hash == digest(body.refreshToken),
            Login.refresh_until > int(time()),
        ).returning(Login.user_id)).scalar_one_or_none()
        if login is None:
            raise HTTPException(401, "Sign in again.")
        return issue(db, db.get(User, login))


@router.post("/logout", status_code=204)
def logout(body: Refresh):
    with Session(engine) as db:
        db.execute(delete(Login).where(Login.refresh_hash == digest(body.refreshToken)))
        db.commit()


