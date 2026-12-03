import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient

from backend.main import app


class ApiRouteTests(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(app)

    def test_health_check(self):
        response = self.client.get("/health")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "healthy")

    def test_root_route(self):
        response = self.client.get("/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["docs"], "/docs")

    @patch("backend.main.get_key_vault_message", return_value="Test greeting from vault")
    def test_data_route_uses_key_vault_greeting(self, _get_secret):
        response = self.client.get("/api/data")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["message"], "Test greeting from vault")
        self.assertEqual(len(response.json()["items"]), 3)

    @patch("backend.main.get_key_vault_message", return_value=None)
    def test_data_route_has_safe_fallback(self, _get_secret):
        response = self.client.get("/api/data")
        self.assertEqual(response.status_code, 200)
        self.assertIn("Hello from the Azure VM", response.json()["message"])


if __name__ == "__main__":
    unittest.main()
