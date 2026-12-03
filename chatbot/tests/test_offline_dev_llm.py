from fastapi.testclient import TestClient

from app.config import DATA_DIR, Settings
from app.llm import LLMClient, OfflineDevLLMClient, make_llm_client


def test_auto_mode_uses_offline_for_placeholder_and_switches_to_real_openai_when_key_set():
    placeholder_cfg = Settings(_env_file=None, openai_api_key="sk-...", offline_dev_llm="auto")
    assert isinstance(make_llm_client(placeholder_cfg), OfflineDevLLMClient)

    real_cfg = Settings(_env_file=None, openai_api_key="configured-test-key-123456", offline_dev_llm="auto")
    assert isinstance(make_llm_client(real_cfg), LLMClient)

    prod_default = Settings(_env_file=None, openai_api_key="sk-...")
    assert isinstance(make_llm_client(prod_default), LLMClient)


def test_full_lifespan_startup_succeeds_with_offline_dev_llm(tmp_path, monkeypatch):
    import app.main as main_mod
    import app.mobile_api as mobile_mod

    cfg = Settings(
        _env_file=None,
        openai_api_key="sk-...",
        offline_dev_llm="auto",
        database_url=f"sqlite:///{(tmp_path / 'offline.db').as_posix()}",
        mobile_demo_tokens=True,
    )
    monkeypatch.setattr(main_mod, "get_settings", lambda: cfg)
    monkeypatch.setattr(main_mod, "RUNTIME_DIR", tmp_path / "runtime")
    monkeypatch.setattr(mobile_mod, "get_settings", lambda: cfg)
    main_mod.app.state.pipeline = None

    with TestClient(main_mod.app) as client:
        health = client.get("/health")
        assert health.status_code == 200
        res = client.post(
            "/chatbot/messages",
            headers={"Authorization": "Bearer demo-session-usr_1"},
            json={"text": "Aku lagi stres tugas kuliah akhir semester"},
        )
        assert res.status_code == 200
        body = res.json()
        assert body["role"] == "assistant"
        assert body["type"] == "normal"
        assert len(body["text"]) > 20
        assert (tmp_path / "runtime").exists()
        assert DATA_DIR.exists()
    main_mod.app.state.pipeline = None
