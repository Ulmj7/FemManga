from argparse import ArgumentParser
from contextlib import ExitStack
from getpass import getpass
from pathlib import Path
import re

from sqlalchemy import select
from sqlalchemy.orm import Session

import app  # noqa: F401  Defines every table and checks the configured database.
from auth import new_user
from storage import Chapter, DuplicateChapter, Series, User, engine, publish


def create_admin(email):
    email = email.strip().casefold()
    with Session(engine) as db:
        if db.scalar(select(User.id).where(User.email == email)):
            raise SystemExit("An account with that email already exists.")
        password = getpass("New admin password: ")
        if not 8 <= len(password) <= 128:
            raise SystemExit("Use a password between 8 and 128 characters.")
        db.add(new_user(email, "Novelle Admin", password, "ADMIN"))
        db.commit()
    print(f"Created administrator {email}.")


def images(directory):
    return [page for page in directory.iterdir()
            if page.is_file() and page.suffix.lower() in (".jpg", ".jpeg", ".png", ".webp")]


def import_directory(root, replace_finished):
    imported = replaced = skipped = 0
    for title in sorted(root.iterdir()):
        if not title.is_dir():
            continue
        for chapter in sorted(title.iterdir()):
            match = re.match(r"Chapter\s+(\d+(?:\.\d+)?)", chapter.name, re.I)
            if not chapter.is_dir() or match is None:
                continue
            number = float(match.group(1))
            pages = images(chapter)
            finished_dir = chapter / "finished"
            finished = images(finished_dir) if finished_dir.is_dir() else []
            # A complete finished set replaces its corresponding original pages.
            use_finished = bool(finished) and (
                not pages or
                (len(finished) == len(pages) and {p.stem for p in finished} == {p.stem for p in pages})
            )
            if use_finished:
                pages = finished
            with Session(engine) as db:
                existing = db.scalar(select(Chapter.id).join(Series).where(
                    Series.name_key == title.name.casefold(), Chapter.number == number,
                ))
            replacing = bool(existing and replace_finished and use_finished)
            if existing and not replacing:
                skipped += 1
                continue
            with ExitStack() as stack:
                sources = [(page.name, stack.enter_context(page.open("rb"))) for page in pages]
                try:
                    publish(title.name, number, chapter.name, sources, replace_existing=replacing)
                except DuplicateChapter:
                    skipped += 1
                    continue
                except ValueError as error:
                    raise SystemExit(f"{title.name} / {chapter.name}: {error}") from error
            if replacing:
                replaced += 1
            else:
                imported += 1
    print(f"Imported {imported} chapter(s), replaced {replaced} with finished editions, skipped {skipped} existing.")


if __name__ == "__main__":
    parser = ArgumentParser(description="Manage the Novelle LAN catalog.")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("create-admin").add_argument("email")
    importer = commands.add_parser("import")
    importer.add_argument("directory", type=Path)
    importer.add_argument("--replace-finished", action="store_true")
    args = parser.parse_args()
    if args.command == "create-admin":
        create_admin(args.email)
    else:
        import_directory(args.directory, args.replace_finished)
