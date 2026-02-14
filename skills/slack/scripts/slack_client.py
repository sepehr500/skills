#!/usr/bin/env python3
"""
Slack SDK client wrapper for Claude Code skill.
Provides common operations using the official Python Slack SDK.
"""

import os
import sys
import json
from datetime import datetime
from typing import Optional

try:
    from slack_sdk import WebClient
    from slack_sdk.errors import SlackApiError
except ImportError:
    print("Error: slack_sdk not installed. Run: pip install slack-sdk", file=sys.stderr)
    sys.exit(1)


def get_client(token: Optional[str] = None) -> WebClient:
    """Get a Slack WebClient instance."""
    token = token or os.environ.get("SLACK_TOKEN")
    if not token:
        raise ValueError("SLACK_TOKEN environment variable is required")
    return WebClient(token=token)


def test_auth(client: Optional[WebClient] = None) -> dict:
    """Test authentication and return user info."""
    client = client or get_client()
    response = client.auth_test()
    return {
        "ok": response["ok"],
        "user": response.get("user"),
        "user_id": response.get("user_id"),
        "team": response.get("team"),
    }


def search_messages(
    query: str,
    count: int = 10,
    sort: str = "timestamp",
    sort_dir: str = "desc",
    client: Optional[WebClient] = None,
) -> list:
    """
    Search messages using Slack's search API.

    Query operators:
    - from:me - messages you sent
    - from:username - messages from a specific user
    - to:username - messages in DMs with a user
    - in:channel - messages in a specific channel
    - has:link / has:file - messages with links or files
    - before:YYYY-MM-DD / after:YYYY-MM-DD - date filters
    """
    client = client or get_client()
    response = client.search_messages(
        query=query,
        count=count,
        sort=sort,
        sort_dir=sort_dir,
    )
    matches = response.get("messages", {}).get("matches", [])
    return [
        {
            "text": m.get("text"),
            "ts": m.get("ts"),
            "user": m.get("user"),
            "channel": m.get("channel", {}).get("id") if isinstance(m.get("channel"), dict) else m.get("channel"),
            "permalink": m.get("permalink"),
        }
        for m in matches
    ]


def list_users(limit: int = 500, client: Optional[WebClient] = None) -> list:
    """List all users in the workspace."""
    client = client or get_client()
    response = client.users_list(limit=limit)
    return [
        {
            "id": m.get("id"),
            "name": m.get("name"),
            "real_name": m.get("real_name"),
            "email": m.get("profile", {}).get("email"),
        }
        for m in response.get("members", [])
        if not m.get("deleted") and not m.get("is_bot")
    ]


def find_user(name: str, client: Optional[WebClient] = None) -> Optional[dict]:
    """Find a user by name (case-insensitive partial match)."""
    users = list_users(client=client)
    name_lower = name.lower()
    for user in users:
        if name_lower in (user.get("name") or "").lower() or \
           name_lower in (user.get("real_name") or "").lower():
            return user
    return None


def get_dm_channel(user_id: str, client: Optional[WebClient] = None) -> Optional[str]:
    """Get or create a DM channel with a user."""
    client = client or get_client()
    response = client.conversations_open(users=[user_id])
    return response.get("channel", {}).get("id")


def list_conversations(
    types: str = "im",
    limit: int = 500,
    client: Optional[WebClient] = None,
) -> list:
    """List conversations (DMs, channels, etc.)."""
    client = client or get_client()
    response = client.conversations_list(types=types, limit=limit)
    return [
        {
            "id": c.get("id"),
            "name": c.get("name"),
            "user": c.get("user"),
            "is_im": c.get("is_im"),
            "is_channel": c.get("is_channel"),
        }
        for c in response.get("channels", [])
    ]


def read_messages(
    channel_id: str,
    limit: int = 10,
    oldest: Optional[str] = None,
    client: Optional[WebClient] = None,
) -> list:
    """Read messages from a channel or DM."""
    client = client or get_client()
    kwargs = {"channel": channel_id, "limit": limit}
    if oldest:
        kwargs["oldest"] = oldest
    response = client.conversations_history(**kwargs)
    return [
        {
            "user": m.get("user"),
            "text": m.get("text"),
            "ts": m.get("ts"),
            "thread_ts": m.get("thread_ts"),
        }
        for m in response.get("messages", [])
    ]


def send_message(
    channel_id: str,
    text: str,
    thread_ts: Optional[str] = None,
    client: Optional[WebClient] = None,
) -> dict:
    """Send a message to a channel or DM."""
    client = client or get_client()
    kwargs = {"channel": channel_id, "text": text}
    if thread_ts:
        kwargs["thread_ts"] = thread_ts
    response = client.chat_postMessage(**kwargs)
    return {
        "ok": response["ok"],
        "ts": response.get("ts"),
        "channel": response.get("channel"),
    }


def get_file_info(file_id: str, client: Optional[WebClient] = None) -> dict:
    """Get information about a file."""
    client = client or get_client()
    response = client.files_info(file=file_id)
    file_info = response.get("file", {})
    return {
        "name": file_info.get("name"),
        "url_private_download": file_info.get("url_private_download"),
        "mimetype": file_info.get("mimetype"),
        "size": file_info.get("size"),
    }


def download_file(
    url: str,
    output_path: str,
    client: Optional[WebClient] = None,
) -> str:
    """Download a file from Slack."""
    import urllib.request

    token = os.environ.get("SLACK_TOKEN")
    if not token:
        raise ValueError("SLACK_TOKEN environment variable is required")

    req = urllib.request.Request(url)
    req.add_header("Authorization", f"Bearer {token}")

    with urllib.request.urlopen(req) as response:
        with open(output_path, "wb") as f:
            f.write(response.read())

    return output_path


def upload_file(
    file_path: str,
    channel_id: str,
    title: Optional[str] = None,
    initial_comment: Optional[str] = None,
    client: Optional[WebClient] = None,
) -> dict:
    """Upload a file to a channel."""
    client = client or get_client()

    # Get file size
    file_size = os.path.getsize(file_path)
    filename = os.path.basename(file_path)
    title = title or filename

    # Get upload URL
    response = client.files_getUploadURLExternal(
        filename=filename,
        length=file_size,
    )
    upload_url = response["upload_url"]
    file_id = response["file_id"]

    # Upload the file content
    import urllib.request
    with open(file_path, "rb") as f:
        req = urllib.request.Request(upload_url, data=f.read(), method="POST")
        urllib.request.urlopen(req)

    # Complete the upload
    response = client.files_completeUploadExternal(
        files=[{"id": file_id, "title": title}],
        channel_id=channel_id,
        initial_comment=initial_comment,
    )

    return {"ok": response["ok"], "file_id": file_id}


def main():
    """CLI interface for common operations."""
    import argparse

    parser = argparse.ArgumentParser(description="Slack SDK client")
    subparsers = parser.add_subparsers(dest="command", required=True)

    # auth.test
    subparsers.add_parser("auth", help="Test authentication")

    # search
    search_parser = subparsers.add_parser("search", help="Search messages")
    search_parser.add_argument("query", help="Search query")
    search_parser.add_argument("--count", type=int, default=10)
    search_parser.add_argument("--sort", default="timestamp")
    search_parser.add_argument("--sort-dir", default="desc")

    # users
    subparsers.add_parser("users", help="List users")

    # find-user
    find_user_parser = subparsers.add_parser("find-user", help="Find a user by name")
    find_user_parser.add_argument("name", help="User name to search for")

    # conversations
    conv_parser = subparsers.add_parser("conversations", help="List conversations")
    conv_parser.add_argument("--types", default="im", help="Conversation types (im, public_channel, etc.)")

    # dm-channel
    dm_parser = subparsers.add_parser("dm-channel", help="Get DM channel with user")
    dm_parser.add_argument("user_id", help="User ID")

    # read
    read_parser = subparsers.add_parser("read", help="Read messages from channel")
    read_parser.add_argument("channel_id", help="Channel ID")
    read_parser.add_argument("--limit", type=int, default=10)
    read_parser.add_argument("--oldest", help="Only messages after this timestamp")

    # send
    send_parser = subparsers.add_parser("send", help="Send a message")
    send_parser.add_argument("channel_id", help="Channel ID")
    send_parser.add_argument("text", help="Message text")
    send_parser.add_argument("--thread-ts", help="Thread timestamp for replies")

    args = parser.parse_args()

    try:
        if args.command == "auth":
            result = test_auth()
        elif args.command == "search":
            result = search_messages(
                args.query,
                count=args.count,
                sort=args.sort,
                sort_dir=args.sort_dir,
            )
        elif args.command == "users":
            result = list_users()
        elif args.command == "find-user":
            result = find_user(args.name)
        elif args.command == "conversations":
            result = list_conversations(types=args.types)
        elif args.command == "dm-channel":
            result = {"channel_id": get_dm_channel(args.user_id)}
        elif args.command == "read":
            result = read_messages(
                args.channel_id,
                limit=args.limit,
                oldest=args.oldest,
            )
        elif args.command == "send":
            result = send_message(
                args.channel_id,
                args.text,
                thread_ts=args.thread_ts,
            )
        else:
            parser.print_help()
            sys.exit(1)

        print(json.dumps(result, indent=2, default=str))

    except SlackApiError as e:
        print(json.dumps({"error": str(e), "response": e.response.data}, indent=2), file=sys.stderr)
        sys.exit(1)
    except Exception as e:
        print(json.dumps({"error": str(e)}, indent=2), file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
