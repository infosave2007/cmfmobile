"""Check ONE through the same C ABI as Flutter. Run the host agent_smoke first."""
import json
import subprocess
import sys
from pathlib import Path


def run(smoke, model):
    messages = ["Embryo guide", "Справка Эмбрио", "Embryo 指南", "/one test",
                "/one check 1", "Память Эмбрио?", "/one check 2", "/one check 3",
                "/weather New York", "/one"]
    requests = [{"id": i, "messages": [{"role": "user", "content": text}],
                 "options": {"builtin_tools": True, "greedy": True}} for i, text in enumerate(messages)]
    requests.append({"id": 10, "messages": [{"role": "user", "content": "/one check 1"}],
                     "options": {"builtin_tools": False}})
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        cases = Path(tmp) / "cases.jsonl"
        cases.write_text("".join(json.dumps(r) + "\n" for r in requests), encoding="utf8")
        p = subprocess.run([smoke, model, str(cases)], check=True, stdout=subprocess.PIPE,
                           encoding="utf8", timeout=240)
        results = [json.loads(line) for line in p.stdout.splitlines() if line.startswith("{")]
    assert [r["id"] for r in results] == list(range(len(requests)))
    for i, r in enumerate(results):
        if i != 10:
            assert not r["error"], r
        if i in (0, 1, 2, 5):
            assert r["route"]["target"] == "portable_card" and r["tokens"] == 0, r
            assert r["tools"] == {}, "stale tool response"
        if i in (4, 6, 7):
            expected = {4: "611", 6: "5", 7: "db.log"}[i]
            tool = r["tools"]
            assert r["tokens"] > 0 and tool["text"].strip() == expected, r
            call, = tool["calls"]
            assert call["name"] == "table" and call["result"] == expected, r
    roles = json.loads(results[3]["text"])["roles"]
    assert roles["decisions"] == 240 and roles["correct"] == 64, roles
    assert json.loads(results[8]["text"]) == {
        "name": "weather", "arguments": {"city": "New York"}, "executed": False}
    assert results[9]["route"]["target"] == "portable_info"
    assert results[10]["tokens"] == -1 and "builtin_tools" in results[10]["error"]
    print("PASS · cards EN/RU/ZH; FCD 64/80; table 3/3; stale result cleared; proposal; tools off")


if __name__ == "__main__":
    if len(sys.argv) != 3 or not __debug__:
        raise SystemExit("python3 one_checks.py path/to/agent_smoke model.cmf")
    run(*sys.argv[1:])
