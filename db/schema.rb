# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.2].define(version: 2026_12_29_000004) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "blacklisted_tokens", force: :cascade do |t|
    t.string "jti"
    t.datetime "exp"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["jti"], name: "index_blacklisted_tokens_on_jti", unique: true
  end

  create_table "class_attendances", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "class_session_id", null: false
    t.string "class_name", null: false
    t.datetime "start_time", null: false
    t.datetime "end_time", null: false
    t.bigint "instructor_id"
    t.string "instructor_name"
    t.bigint "lounge_id"
    t.string "lounge_name"
    t.string "space_label"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["start_time"], name: "index_class_attendances_on_start_time"
    t.index ["user_id", "class_session_id"], name: "idx_class_attendances_user_session", unique: true
    t.index ["user_id", "start_time"], name: "index_class_attendances_on_user_id_and_start_time"
  end

  create_table "class_credit_adjustments", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "admin_user_id"
    t.integer "amount", null: false
    t.text "reason", null: false
    t.jsonb "credit_ids", default: [], null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["admin_user_id"], name: "index_class_credit_adjustments_on_admin_user_id"
    t.index ["created_at"], name: "index_class_credit_adjustments_on_created_at"
    t.index ["user_id"], name: "index_class_credit_adjustments_on_user_id"
  end

  create_table "class_credits", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "reservation_id"
    t.string "status", default: "unused"
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "expires_at"
    t.index ["expires_at"], name: "index_class_credits_on_expires_at"
    t.index ["reservation_id"], name: "index_class_credits_on_reservation_id"
    t.index ["user_id"], name: "index_class_credits_on_user_id"
  end

  create_table "class_packages", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.integer "class_count", null: false
    t.integer "price", null: false
    t.string "currency", default: "mxn", null: false
    t.boolean "status", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "unlimited", default: false, null: false
    t.integer "expires_in_days"
    t.integer "daily_limit"
    t.datetime "archived_at"
  end

  create_table "class_session_template_items", force: :cascade do |t|
    t.bigint "class_session_template_id", null: false
    t.integer "day_of_week", null: false
    t.time "start_time", null: false
    t.time "end_time", null: false
    t.string "name", null: false
    t.text "description"
    t.bigint "instructor_id", null: false
    t.bigint "lounge_id", null: false
    t.integer "price", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["class_session_template_id", "day_of_week", "start_time"], name: "idx_template_items_day_start"
    t.index ["class_session_template_id"], name: "idx_on_class_session_template_id_897f593401"
    t.index ["instructor_id"], name: "index_class_session_template_items_on_instructor_id"
    t.index ["lounge_id"], name: "index_class_session_template_items_on_lounge_id"
    t.check_constraint "day_of_week >= 0 AND day_of_week <= 6", name: "chk_class_session_template_items_day"
  end

  create_table "class_session_template_publications", force: :cascade do |t|
    t.bigint "class_session_template_id", null: false
    t.date "week_start", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["class_session_template_id", "week_start"], name: "idx_template_publications_template_week", unique: true
    t.index ["class_session_template_id"], name: "idx_on_class_session_template_id_becc0054f3"
  end

  create_table "class_session_templates", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying, 'archived'::character varying]::text[])", name: "chk_class_session_templates_status"
  end

  create_table "class_sessions", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.datetime "start_time", null: false
    t.datetime "end_time", null: false
    t.bigint "instructor_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "lounge_id"
    t.integer "price"
    t.datetime "deleted_at"
    t.bigint "class_session_template_publication_id"
    t.string "closed_reason"
    t.bigint "closed_by_id"
    t.index ["class_session_template_publication_id"], name: "index_class_sessions_on_class_session_template_publication_id"
    t.index ["closed_by_id"], name: "index_class_sessions_on_closed_by_id"
    t.index ["deleted_at"], name: "index_class_sessions_on_deleted_at"
    t.index ["instructor_id"], name: "index_class_sessions_on_instructor_id"
    t.index ["lounge_id"], name: "index_class_sessions_on_lounge_id"
  end

  create_table "class_spaces", force: :cascade do |t|
    t.bigint "class_session_id", null: false
    t.string "label"
    t.integer "x"
    t.integer "y"
    t.integer "status", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["class_session_id"], name: "index_class_spaces_on_class_session_id"
  end

  create_table "class_waitlist_notifications", force: :cascade do |t|
    t.bigint "class_session_id", null: false
    t.bigint "user_id", null: false
    t.datetime "notified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["class_session_id", "user_id"], name: "idx_on_class_session_id_user_id_b51f4eb9ca", unique: true
    t.index ["class_session_id"], name: "index_class_waitlist_notifications_on_class_session_id"
    t.index ["user_id"], name: "index_class_waitlist_notifications_on_user_id"
  end

  create_table "coupon_usages", force: :cascade do |t|
    t.bigint "coupon_id", null: false
    t.bigint "user_id", null: false
    t.bigint "transaction_id", null: false
    t.jsonb "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["coupon_id", "user_id"], name: "index_coupon_usages_on_coupon_id_and_user_id"
    t.index ["coupon_id"], name: "index_coupon_usages_on_coupon_id"
    t.index ["transaction_id"], name: "index_coupon_usages_on_transaction_id"
    t.index ["user_id"], name: "index_coupon_usages_on_user_id"
  end

  create_table "coupons", force: :cascade do |t|
    t.string "code", null: false
    t.string "discount_type", default: "percentage", null: false
    t.string "discount_value", null: false
    t.integer "usage_limit"
    t.integer "usage_limit_per_user"
    t.boolean "only_new_users", default: false
    t.boolean "active", default: true
    t.datetime "starts_at"
    t.datetime "ends_at"
    t.jsonb "metadata"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "times_used"
    t.index ["code"], name: "index_coupons_on_code", unique: true
  end

  create_table "devices", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "expo_push_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_devices_on_user_id"
  end

  create_table "idempotency_requests", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "key", null: false
    t.string "endpoint", null: false
    t.string "request_fingerprint", null: false
    t.string "status", default: "processing", null: false
    t.jsonb "response_body"
    t.integer "response_status"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["expires_at"], name: "index_idempotency_requests_on_expires_at"
    t.index ["key"], name: "idx_idempotency_requests_unique_key", unique: true
    t.index ["user_id"], name: "index_idempotency_requests_on_user_id"
  end

  create_table "injuries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "injury_type"
    t.text "description"
    t.string "severity"
    t.date "date_ocurred"
    t.boolean "recovered"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_injuries_on_user_id"
  end

  create_table "lounge_designs", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.jsonb "layout_json", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "archived_at"
  end

  create_table "lounges", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.bigint "lounge_design_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "archived_at"
    t.index ["lounge_design_id"], name: "index_lounges_on_lounge_design_id"
  end

  create_table "notification_deliveries", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "event_key", null: false
    t.string "channel", null: false
    t.string "status", null: false
    t.string "title"
    t.text "body"
    t.jsonb "tickets", default: [], null: false
    t.text "error"
    t.datetime "sent_at"
    t.datetime "receipts_checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_key", "user_id", "channel"], name: "idx_notification_deliveries_once", unique: true
    t.index ["sent_at"], name: "idx_notification_deliveries_pending_receipts", where: "(receipts_checked_at IS NULL)"
    t.index ["user_id"], name: "index_notification_deliveries_on_user_id"
  end

  create_table "refresh_token_users", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "jti"
    t.string "user_agent"
    t.string "ip"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["jti"], name: "index_refresh_token_users_on_jti"
    t.index ["user_id"], name: "index_refresh_token_users_on_user_id"
  end

  create_table "reservations", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "class_session_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "class_space_id", null: false
    t.boolean "status", default: true
    t.string "paid_with"
    t.bigint "user_class_package_id"
    t.datetime "cancelled_at"
    t.bigint "cancelled_by_id"
    t.index ["cancelled_by_id"], name: "index_reservations_on_cancelled_by_id"
    t.index ["class_session_id"], name: "index_reservations_on_class_session_id"
    t.index ["class_space_id"], name: "index_reservations_on_class_space_id"
    t.index ["user_class_package_id"], name: "index_reservations_on_user_class_package_id"
    t.index ["user_id"], name: "index_reservations_on_user_id"
  end

  create_table "studio_settings", force: :cascade do |t|
    t.integer "singleton_key", default: 0, null: false
    t.string "phone", null: false
    t.string "whatsapp"
    t.string "email", null: false
    t.string "address", null: false
    t.string "city", null: false
    t.text "maps_embed_url"
    t.string "instagram_url"
    t.jsonb "opening_hours", default: [], null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["singleton_key"], name: "index_studio_settings_on_singleton_key", unique: true
    t.index ["updated_by_id"], name: "index_studio_settings_on_updated_by_id"
  end

  create_table "transactions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "amount", null: false
    t.string "currency", default: "mxn", null: false
    t.string "transaction_type", null: false
    t.integer "reference_id", null: false
    t.string "reference_type", null: false
    t.string "payment_intent_id", null: false
    t.jsonb "metadata"
    t.string "status", default: "pending", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_transactions_on_user_id"
  end

  create_table "user_class_packages", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "class_package_id", null: false
    t.integer "remaining_classes", null: false
    t.string "status", default: "active", null: false
    t.datetime "purchased_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "expires_at"
    t.index ["class_package_id"], name: "index_user_class_packages_on_class_package_id"
    t.index ["user_id"], name: "index_user_class_packages_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email"
    t.string "password_digest"
    t.string "name"
    t.string "last_name"
    t.string "phone"
    t.integer "role"
    t.string "provider"
    t.string "uid"
    t.boolean "google_email_verified"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "gender"
    t.date "birthdate"
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.string "has_injuries", default: "pending", null: false
    t.boolean "is_new", default: true
    t.datetime "deleted_at"
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "class_attendances", "users"
  add_foreign_key "class_credit_adjustments", "users"
  add_foreign_key "class_credit_adjustments", "users", column: "admin_user_id"
  add_foreign_key "class_credits", "reservations"
  add_foreign_key "class_credits", "users"
  add_foreign_key "class_session_template_items", "class_session_templates"
  add_foreign_key "class_session_template_items", "lounges"
  add_foreign_key "class_session_template_items", "users", column: "instructor_id"
  add_foreign_key "class_session_template_publications", "class_session_templates"
  add_foreign_key "class_sessions", "class_session_template_publications"
  add_foreign_key "class_sessions", "lounges"
  add_foreign_key "class_sessions", "users", column: "closed_by_id"
  add_foreign_key "class_sessions", "users", column: "instructor_id"
  add_foreign_key "class_spaces", "class_sessions"
  add_foreign_key "class_waitlist_notifications", "class_sessions"
  add_foreign_key "class_waitlist_notifications", "users"
  add_foreign_key "coupon_usages", "coupons"
  add_foreign_key "coupon_usages", "transactions"
  add_foreign_key "coupon_usages", "users"
  add_foreign_key "devices", "users"
  add_foreign_key "idempotency_requests", "users"
  add_foreign_key "injuries", "users"
  add_foreign_key "lounges", "lounge_designs"
  add_foreign_key "notification_deliveries", "users"
  add_foreign_key "refresh_token_users", "users"
  add_foreign_key "reservations", "class_sessions"
  add_foreign_key "reservations", "class_spaces"
  add_foreign_key "reservations", "user_class_packages"
  add_foreign_key "reservations", "users"
  add_foreign_key "reservations", "users", column: "cancelled_by_id"
  add_foreign_key "studio_settings", "users", column: "updated_by_id"
  add_foreign_key "transactions", "users"
  add_foreign_key "user_class_packages", "class_packages"
  add_foreign_key "user_class_packages", "users"
end
