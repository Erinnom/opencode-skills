---
name: vision-image
description: Read and describe images by sending them to the local NInfer vision server (localhost:8080). Load when the user asks to read, describe, extract text from, or analyze a local image file (PNG, JPG, JPEG, GIF, WebP). Do NOT load for generic image viewing, editing, or when the user wants to see an image directly.
license: CC-BY-NC-4.0
---

# Vision Image Analysis

## Purpose

Send local image files to the running NInfer server with `--vision` for vision-based analysis. The server processes the image via its vision tower and returns a text description.

## How It Works

This model cannot read images natively, but the NInfer server at `localhost:8080` accepts images via its OpenAI-compatible API when `--vision` is enabled. Images are encoded as base64 data URIs and sent in a chat completion request.

## Prerequisites

- NInfer server running with `--vision` flag (service: `systemctl --user status ninfer.service`)
- Server accessible at `http://localhost:8080`

## Workflow

### 1. Check server status

```bash
systemctl --user status ninfer.service
```

If not running: `systemctl --user restart ninfer.service`

### 2. Encode and send the image

Always use Python for reliability — bash base64 encoding can exceed argument length limits with large images.

```bash
python3 << 'EOF'
import base64, json, urllib.request

image_path = "PATH/TO/IMAGE"
with open(image_path, "rb") as f:
    img_b64 = base64.b64encode(f.read()).decode()

mime = "image/png" if image_path.endswith(".png") else "image/jpeg" if image_path.endswith((".jpg", ".jpeg")) else "image/png"

payload = {
    "model": "qwen3.6-35b-a3b",
    "messages": [{
        "role": "user",
        "content": [
            {
                "type": "image_url",
                "image_url": {"url": f"data:{mime};base64,{img_b64}"}
            },
            {"type": "text", "text": USER_QUESTION}
        ]
    }],
    "max_tokens": 1000
}

req = urllib.request.Request(
    "http://localhost:8080/v1/chat/completions",
    data=json.dumps(payload).encode(),
    headers={"Content-Type": "application/json"}
)

with urllib.request.urlopen(req, timeout=120) as resp:
    result = json.loads(resp.read())
    message = result["choices"][0]["message"]
    # The actual response is in reasoning_content (chain-of-thought mode)
    print(message.get("reasoning_content") or message["content"])
EOF
```

Replace `PATH/TO/IMAGE` with the actual file path and `USER_QUESTION` with the user's prompt.

### 3. Parse the response

The model uses chain-of-thought thinking, so the analysis is in `reasoning_content`. The `content` field is empty. Always check `reasoning_content` first, fall back to `content`.

## Supported Formats

- PNG, JPG/JPEG, GIF, WebP, BMP, TIFF (as long as the filesystem contains them)

## Error Handling

- **`image_url must use HTTP(S) or a data URI`**: Ensure the format is exactly `data:IMAGE/MIME;base64,` with no spaces.
- **`Argument list too long`**: Use Python instead of bash base64 for large images.
- **Timeout**: Set `timeout=120` or higher for large images or slow GPUs.
- **Server not running**: Check with `systemctl --user status ninfer.service`

## Anti-Patterns

- Using `read` tool on image files — it loads the file but the model cannot see it
- Using bash `base64` with long output — hits argument length limits; use Python
- Sending `file://` URIs — NInfer requires data URIs (base64) or HTTP(S) URLs
- Forgetting to check `reasoning_content` — the output is there, not in `content`

## Checklist

- [ ] NInfer server is running with `--vision`
- [ ] Image path is valid and readable
- [ ] Python is used for encoding (not bash base64)
- [ ] Data URI format is `data:mime;base64,<string>`
- [ ] `reasoning_content` is checked in the response
