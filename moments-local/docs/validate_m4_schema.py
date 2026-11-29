"""Design-only M4 schema checks. Not linked to formal iOS application."""
import pathlib
import sqlite3
import unittest

SQL = pathlib.Path(__file__).with_name("M4_SCHEMA_DRAFT.sql").read_text(encoding="utf-8")
T = "2026-11-29T12:00:00Z"


class M4SchemaTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript(SQL)

    def tearDown(self):
        self.db.close()

    def voucher(self, id="voucher1", state="pool"):
        self.db.execute(
            "INSERT INTO voucher(id,issuer_key,receiver_key,title,route,state,created_at,updated_at)"
            " VALUES (?,?,?,?,?,?,?,?)",
            (id, "A", "B", "看电影", "pool", state, T, T),
        )

    def grant(self, id="grant1", qty=2, sender="A", receiver="B", operation="opGrant1"):
        self.db.execute(
            "INSERT INTO draw_chance_grant"
            "(grant_id,sender_key,receiver_key,qty,operation_id,pair_epoch,signature,received_at)"
            " VALUES (?,?,?,?,?,?,?,?)",
            (id, sender, receiver, qty, operation, 1, b"fake-signed-by-app", T),
        )

    def test_schema_tables(self):
        tables = {r[0] for r in self.db.execute(
            "SELECT name FROM sqlite_master WHERE type='table'"
        )}
        self.assertTrue({
            "memory", "checkin", "point_event", "voucher", "draw_chance_grant",
            "draw_chance_spend", "operation_log", "exchange_inbox",
            "exchange_receipt", "shared_item", "sync_checkpoint"
        }.issubset(tables))

    def test_checkin_and_points_daily_uniqueness(self):
        self.db.execute(
            "INSERT INTO checkin(id,owner_key,local_day,timezone_id,revision,created_at)"
            " VALUES (?,?,?,?,?,?)",
            ("check1", "B", "2026-11-29", "Asia/Shanghai", 1, T),
        )
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(
                "INSERT INTO checkin(id,owner_key,local_day,timezone_id,revision,created_at)"
                " VALUES (?,?,?,?,?,?)",
                ("check2", "B", "2026-11-29", "Asia/Shanghai", 2, T),
            )
        self.db.execute(
            "INSERT INTO point_event(id,owner_key,event_key,kind,delta,local_day,created_at)"
            " VALUES (?,?,?,?,?,?,?)",
            ("point1", "B", "first_memory:2026-11-29", "first_memory", 3, "2026-11-29", T),
        )
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(
                "INSERT INTO point_event(id,owner_key,event_key,kind,delta,local_day,created_at)"
                " VALUES (?,?,?,?,?,?,?)",
                ("point2", "B", "first_memory:2026-11-29", "first_memory", 3, "2026-11-29", T),
            )

    def test_grant_validation_and_duplicate_prevention(self):
        self.grant()
        with self.assertRaises(sqlite3.IntegrityError):
            self.grant()
        with self.assertRaises(sqlite3.IntegrityError):
            self.grant(id="zero", qty=0, operation="zeroOp")
        with self.assertRaises(sqlite3.IntegrityError):
            self.grant(id="self", sender="B", receiver="B", operation="selfOp")
        self.assertEqual(self.db.execute("SELECT count(*) FROM draw_chance_grant").fetchone()[0], 1)

    def test_draw_spend_and_voucher_are_unique_and_do_not_touch_points(self):
        self.voucher()
        self.grant()
        self.db.commit()
        self.db.execute("BEGIN IMMEDIATE")
        self.db.execute(
            "INSERT INTO draw_chance_spend"
            "(draw_op_id,grant_id,slot_index,receiver_key,voucher_id,consumed_at)"
            " VALUES (?,?,?,?,?,?)",
            ("draw1", "grant1", 0, "B", "voucher1", T),
        )
        count = self.db.execute(
            "UPDATE voucher SET state='usable',claim_op_id=?,updated_at=?"
            " WHERE id=? AND state='pool'",
            ("draw1", T, "voucher1"),
        ).rowcount
        self.assertEqual(count, 1)
        self.db.commit()
        self.assertEqual(self.db.execute("SELECT count(*) FROM point_event").fetchone()[0], 0)
        self.assertEqual(self.db.execute("SELECT state FROM voucher WHERE id='voucher1'").fetchone()[0], "usable")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(
                "INSERT INTO draw_chance_spend"
                "(draw_op_id,grant_id,slot_index,receiver_key,voucher_id,consumed_at)"
                " VALUES (?,?,?,?,?,?)",
                ("draw2", "grant1", 0, "B", "voucher1", T),
            )
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(
                "INSERT INTO draw_chance_spend"
                "(draw_op_id,grant_id,slot_index,receiver_key,voucher_id,consumed_at)"
                " VALUES (?,?,?,?,?,?)",
                ("draw3", "grant1", 1, "B", "voucher1", T),
            )
        self.assertEqual(self.db.execute("SELECT count(*) FROM draw_chance_spend").fetchone()[0], 1)

    def test_bundle_grant_and_voucher_roll_back_together(self):
        self.db.commit()
        try:
            self.db.execute("BEGIN IMMEDIATE")
            self.voucher("voucher_bundle")
            self.grant("grant_bundle", qty=1, operation="grant_bundle_op")
            self.db.execute(
                "INSERT INTO voucher"
                "(id,issuer_key,receiver_key,title,route,state,created_at,updated_at)"
                " VALUES (?,?,?,?,?,?,?,?)",
                ("voucher_bundle", "A", "B", "duplicate", "pool", "pool", T, T),
            )
            self.db.commit()
            self.fail("Expected a forced bundle failure")
        except sqlite3.IntegrityError:
            self.db.rollback()
        self.assertEqual(
            self.db.execute("SELECT count(*) FROM voucher WHERE id='voucher_bundle'").fetchone()[0], 0
        )
        self.assertEqual(
            self.db.execute("SELECT count(*) FROM draw_chance_grant WHERE grant_id='grant_bundle'").fetchone()[0], 0
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
