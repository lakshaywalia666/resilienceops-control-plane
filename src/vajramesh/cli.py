from __future__ import annotations

import argparse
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
    return value


def main() -> None:
    args = parser().parse_args()
    database = Path(args.database) if args.database != ":memory:" else args.database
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
    finally:
        store.close()


if __name__ == "__main__":
    main()
