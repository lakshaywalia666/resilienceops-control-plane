from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path

from .api import serve
from .service import VajraMeshService
from .store import Store


def parser() -> argparse.ArgumentParser:
    value = argparse.ArgumentParser(prog="vajramesh")
    value.add_argument(
        "--database", default=os.getenv("VAJRAMESH_DB", "data/vajramesh.db"), help="SQLite path"
    )
    commands = value.add_subparsers(dest="command", required=True)
    serve_command = commands.add_parser("serve", help="run the HTTP API")
    serve_command.add_argument("--host", default=os.getenv("VAJRAMESH_HOST", "127.0.0.1"))
    serve_command.add_argument("--port", type=int, default=int(os.getenv("VAJRAMESH_PORT", "8080")))
    commands.add_parser("demo", help="run the complete local vertical path")
    commands.add_parser("incidents", help="list persisted incidents")
    commands.add_parser("audit", help="list audit records")
    backup_command = commands.add_parser("backup", help="create a consistent SQLite backup")
    backup_command.add_argument("--output", required=True, help="new backup file path")
    verify_command = commands.add_parser(
        "verify-backup", help="restore a backup into an isolated database and verify it"
    )
    verify_command.add_argument("--backup", required=True, help="existing backup file")
    verify_command.add_argument("--restore-target", required=True, help="new temporary restore path")
    return value


def main() -> None:
    args = parser().parse_args()
    if args.command == "verify-backup":
        result = Store.verify_restore(args.backup, args.restore_target)
        print(json.dumps(result, indent=2))
        return
    database = Path(args.database) if args.database != ":memory:" else args.database
    if args.command == "backup" and database != ":memory:" and not database.is_file():
        raise FileNotFoundError(f"live SQLite database not found: {database}")
    store = Store(database)
    service = VajraMeshService(store)
    try:
        if args.command == "serve":
            serve(service, args.host, args.port)
        elif args.command == "demo":
            print(json.dumps(service.run_demo(), indent=2))
        elif args.command == "incidents":
            print(json.dumps(store.list_incidents(), indent=2))
        elif args.command == "audit":
            print(json.dumps(store.audit_records(), indent=2))
        elif args.command == "backup":
            output = Path(args.output)
            result = store.backup_to(output)
            result.update(
                {
                    "path": str(output),
                    "bytes": output.stat().st_size,
                    "sha256": hashlib.sha256(output.read_bytes()).hexdigest(),
                }
            )
            print(json.dumps(result, indent=2))
    finally:
        store.close()


if __name__ == "__main__":
    main()
