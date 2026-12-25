local B = TBYRCS.Bridge
local S = { ready = false }
TBYRCS.Storage = S
local V
local function ident(value)
    assert(type(value) == "string" and value:match("^[%a_][%w_]*$") and #value <= 64, "Invalid SQL identifier")
    return value
end
local function plate(value)
    return tostring(value or ""):match("^%s*(.-)%s*$"):upper()
end
local function decode(value)
    local ok, result = pcall(json.decode, value or "{}")
    return ok and type(result) == "table" and result or {}
end
local function sameHash(a, b)
    return tonumber(a) and tonumber(b) and tonumber(a) % 4294967296 == tonumber(b) % 4294967296
end
function S.initialize()
    local ok, err = pcall(function()
        local esx = B.framework == "esx"
        V = {
            table = Config.Vehicles.Table == "auto" and (esx and "owned_vehicles" or "player_vehicles")
                or Config.Vehicles.Table,
            owner = Config.Vehicles.OwnerColumn == "auto" and (esx and "owner" or "citizenid")
                or Config.Vehicles.OwnerColumn,
            id = Config.Vehicles.IdColumn,
            plate = Config.Vehicles.PlateColumn,
            model = Config.Vehicles.ModelColumn,
            json = Config.Vehicles.ModelIsJSON == "auto" and esx or Config.Vehicles.ModelIsJSON == true,
        }
        if V.id == "auto" then
            if esx then
                V.id = false
            else
                V.id = "id"
            end
        end
        for _, key in ipairs({ "table", "owner", "plate", "model" }) do
            ident(V[key])
        end
        if V.id then
            ident(V.id)
        end
        S.table = ident(Config.Database.InstallationTable)
        local columns = MySQL.query.await("SHOW COLUMNS FROM " .. V.table)
        local found = {}
        for _, c in ipairs(columns or {}) do
            found[c.Field] = true
        end
        -- Standard ESX has no permanent vehicle key. Give each saved row an
        -- RCS-only UUID so registration and owner changes cannot lose its module.
        if esx and Config.Vehicles.IdColumn == "auto" then
            if found.id then
                V.id = "id"
            elseif Config.Vehicles.AutoAddStableId then
                V.id = "rcs_uid"
                if not found.rcs_uid then
                    MySQL.query.await("ALTER TABLE " .. V.table .. " ADD COLUMN rcs_uid VARCHAR(36) NULL")
                end
                MySQL.update.await("UPDATE " .. V.table .. " SET rcs_uid=UUID() WHERE rcs_uid IS NULL OR rcs_uid=''")
                local indexes = MySQL.query.await("SHOW INDEX FROM " .. V.table .. " WHERE Key_name='tby_rcs_uid'")
                if not indexes or #indexes == 0 then
                    MySQL.query.await("ALTER TABLE " .. V.table .. " ADD UNIQUE INDEX tby_rcs_uid (rcs_uid)")
                end
                found.rcs_uid = true
            else
                error(
                    "ESX needs a stable vehicle ID. Enable Vehicles.AutoAddStableId or set IdColumn to an existing permanent ID."
                )
            end
        end
        for _, key in ipairs({ "owner", "plate", "model" }) do
            assert(found[V[key]], "Missing vehicle column " .. V[key])
        end
        if V.id then
            assert(found[V.id], "Missing vehicle ID column " .. V.id)
        end
        MySQL.query.await("CREATE TABLE IF NOT EXISTS " .. S.table .. [[ (
            vehicle_id VARCHAR(100) NOT NULL PRIMARY KEY,
            installed TINYINT NOT NULL DEFAULT 0, charge DOUBLE NOT NULL DEFAULT 1,
            revision INT UNSIGNED NOT NULL DEFAULT 0, module_metadata LONGTEXT NULL,
            updated_by VARCHAR(255) NULL,
            updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]])
        local child = MySQL.query.await("SHOW COLUMNS FROM " .. S.table)
        local types = {}
        for _, c in ipairs(child) do
            types[c.Field] = c.Type
        end
        assert(
            types.vehicle_id and types.vehicle_id:find("varchar", 1, true),
            "Use a new installation table; this release uses string vehicle keys. Do not point it at a legacy INT installation table."
        )
        for _, key in ipairs({ "installed", "charge", "revision", "module_metadata", "updated_by", "updated_at" }) do
            assert(types[key], "Missing installation column " .. key)
        end
        S.profile = { vehicleTable = V.table, installationTable = S.table, idType = "persistent key" }
        S.profile.idColumn = V.id
        -- Adopt earlier v2 plate keys before a registration is changed.
        if V.id then
            local old = MySQL.query.await("SELECT vehicle_id FROM " .. S.table .. " WHERE vehicle_id LIKE 'plate:%'")
            for _, entry in ipairs(old or {}) do
                local matches = MySQL.query.await(
                    "SELECT "
                        .. V.id
                        .. " AS stable_id FROM "
                        .. V.table
                        .. " WHERE UPPER(TRIM("
                        .. V.plate
                        .. "))=? LIMIT 2",
                    { entry.vehicle_id:sub(7) }
                )
                if matches and #matches == 1 and matches[1].stable_id then
                    local key = "id:" .. tostring(matches[1].stable_id)
                    local present =
                        MySQL.single.await("SELECT vehicle_id FROM " .. S.table .. " WHERE vehicle_id=?", { key })
                    if not present then
                        MySQL.update.await(
                            "UPDATE " .. S.table .. " SET vehicle_id=? WHERE vehicle_id=?",
                            { key, entry.vehicle_id }
                        )
                    end
                end
            end
        end
    end)
    S.ready = ok
    S.error = not ok and tostring(err) or nil
    print(ok and "[tby_rcs] Database ready." or ("[tby_rcs] Database setup failed: " .. tostring(err)))
    return ok, err
end
function S.vehicle(entity)
    if not S.ready then
        return nil, "The RCS system is still starting."
    end
    local registration = plate(GetVehicleNumberPlateText(entity))
    if registration == "" then
        return nil, "A saved registration is required."
    end
    local fields = (V.id and V.id or "NULL")
        .. " AS saved_id, "
        .. V.owner
        .. " AS citizenid, "
        .. V.plate
        .. " AS plate, "
        .. V.model
        .. " AS saved_model"
    local rows = MySQL.query.await(
        "SELECT " .. fields .. " FROM " .. V.table .. " WHERE UPPER(TRIM(" .. V.plate .. ")) = ? LIMIT 2",
        { registration }
    )
    if not rows or #rows ~= 1 then
        return nil, "The saved registration is missing or duplicated."
    end
    local row = rows[1]
    if V.id == "rcs_uid" and (not row.saved_id or row.saved_id == "") then
        -- Vehicles purchased after startup also need their permanent key.
        MySQL.update.await(
            "UPDATE "
                .. V.table
                .. " SET rcs_uid=UUID() WHERE UPPER(TRIM("
                .. V.plate
                .. "))=? AND (rcs_uid IS NULL OR rcs_uid='')",
            { registration }
        )
        rows = MySQL.query.await(
            "SELECT " .. fields .. " FROM " .. V.table .. " WHERE UPPER(TRIM(" .. V.plate .. "))=? LIMIT 2",
            { registration }
        )
        if not rows or #rows ~= 1 or not rows[1].saved_id then
            return nil, "Vehicle ID is not ready. Try again."
        end
        row = rows[1]
    end
    local model = V.json and decode(row.saved_model).model or row.saved_model
    model = tonumber(model) or (type(model) == "string" and GetHashKey(model))
    if not sameHash(model, GetEntityModel(entity)) then
        return nil, "Vehicle model does not match the saved registration."
    end
    row.id = V.id and ("id:" .. tostring(row.saved_id)) or ("plate:" .. registration)
    return row
end
function S.get(vehicleId)
    local row = MySQL.single.await("SELECT * FROM " .. S.table .. " WHERE vehicle_id=?", { vehicleId })
    if not row then
        return { vehicle_id = vehicleId, installed = false, charge = 1, revision = 0, metadata = {} }
    end
    row.installed = row.installed == true or tonumber(row.installed) == 1
    row.revision = tonumber(row.revision) or 0
    row.charge = math.max(0, math.min(1, tonumber(row.charge) or 1))
    row.metadata = decode(row.module_metadata)
    return row
end
function S.ensure(vehicleId)
    MySQL.insert.await("INSERT IGNORE INTO " .. S.table .. " (vehicle_id) VALUES (?)", { vehicleId })
end
function S.change(vehicleId, expected, installed, charge, metadata, owner, revision)
    local key = V.id and vehicleId:match("^id:(.+)$") or vehicleId:match("^plate:(.+)$")
    if not key then
        return false
    end
    local column = V.id or ("UPPER(TRIM(" .. V.plate .. "))")
    return MySQL.update.await(
        "UPDATE "
            .. S.table
            .. [[ SET installed=?,charge=?,module_metadata=?,updated_by=?,revision=revision+1
        WHERE vehicle_id=? AND installed=? AND revision=? AND EXISTS (SELECT 1 FROM ]]
            .. V.table
            .. " WHERE "
            .. column
            .. "=? AND "
            .. V.owner
            .. " = BINARY ?)",
        {
            installed and 1 or 0,
            charge,
            json.encode(metadata),
            owner,
            vehicleId,
            expected and 1 or 0,
            revision,
            key,
            owner,
        }
    ) == 1
end
function S.saveCharge(vehicleId, charge, revision)
    MySQL.update(
        "UPDATE " .. S.table .. " SET charge=? WHERE vehicle_id=? AND installed=1 AND revision=?",
        { charge, vehicleId, revision }
    )
end
MySQL.ready(S.initialize)

-- Explicit, repeat-safe migration. Never delete or overwrite a v1 installation.
RegisterCommand("rcsmigratev1", function(src)
    if src ~= 0 then
        return
    end
    local ok, result = pcall(function()
        assert(S.ready, "Storage is not ready")
        assert(B.framework ~= "esx" and V.id == "id", "Legacy v1 migration requires the original QB vehicle IDs")
        local legacy = ident(Config.Database.LegacyTable)
        assert(legacy ~= S.table, "Legacy and destination tables must differ")
        local types = MySQL.query.await("SHOW COLUMNS FROM " .. legacy)
        local found = {}
        for _, column in ipairs(types or {}) do
            found[column.Field] = column.Type
        end
        assert(
            found.vehicle_id and found.vehicle_id:find("int", 1, true),
            "Legacy table is not a v1 INT-key installation table"
        )
        for _, key in ipairs({ "installed", "charge", "revision", "module_metadata", "updated_by" }) do
            assert(found[key], "Missing legacy column " .. key)
        end
        return MySQL.update.await(
            "INSERT IGNORE INTO "
                .. S.table
                .. " (vehicle_id,installed,charge,revision,module_metadata,updated_by) SELECT CONCAT('id:',old.vehicle_id),old.installed,old.charge,old.revision,old.module_metadata,old.updated_by FROM "
                .. legacy
                .. " old JOIN "
                .. V.table
                .. " saved ON saved.id=old.vehicle_id"
        )
    end)
    print(
        "[tby_rcs] Legacy migration "
            .. (
                ok and ("complete; inserted " .. tostring(result) .. " records. Original table retained.")
                or ("stopped: " .. tostring(result))
            )
    )
end, true)
