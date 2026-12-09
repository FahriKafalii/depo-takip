// Unicode White_Space characters. SQLite's default trim only removes spaces.
const _whitespace =
    'char(9,10,11,12,13,32,133,160,5760,8192,8193,8194,8195,8196,8197,'
    '8198,8199,8200,8201,8202,8232,8233,8239,8287,12288)';

/// Each entry contains the ordered SQL statements for one new schema version.
const inventorySchemaMigrations = <List<String>>[
  [
    '''
    CREATE TABLE products (
      id INTEGER PRIMARY KEY,
      name TEXT NOT NULL
        CHECK (typeof(name) = 'text' AND length(trim(name, $_whitespace)) > 0),
      unit TEXT NOT NULL CHECK (unit IN ('litre', 'kilogram', 'piece')),
      quantity_scale INTEGER NOT NULL
        CHECK (typeof(quantity_scale) = 'integer'
          AND quantity_scale IN (1, 10, 100, 1000)
          AND (unit <> 'piece' OR quantity_scale = 1)),
      min_stock INTEGER NOT NULL
        CHECK (typeof(min_stock) = 'integer' AND min_stock >= 0),
      is_active INTEGER NOT NULL DEFAULT 1
        CHECK (typeof(is_active) = 'integer' AND is_active IN (0, 1)),
      created_at INTEGER NOT NULL
        CHECK (typeof(created_at) = 'integer' AND created_at >= 0),
      updated_at INTEGER NOT NULL
        CHECK (typeof(updated_at) = 'integer' AND updated_at >= created_at)
    )
    ''',
    '''
    CREATE TABLE stock_movements (
      id INTEGER PRIMARY KEY,
      product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
      operation_id TEXT NOT NULL UNIQUE
        CHECK (typeof(operation_id) = 'text'
          AND length(trim(operation_id, $_whitespace)) > 0),
      type TEXT NOT NULL CHECK (type IN ('incoming', 'outgoing')),
      quantity INTEGER NOT NULL
        CHECK (typeof(quantity) = 'integer' AND quantity > 0),
      person TEXT CHECK (person IS NULL OR typeof(person) = 'text'),
      note TEXT CHECK (note IS NULL OR typeof(note) = 'text'),
      created_at INTEGER NOT NULL
        CHECK (typeof(created_at) = 'integer' AND created_at >= 0),
      reversal_of INTEGER UNIQUE REFERENCES stock_movements(id) ON DELETE RESTRICT,
      CHECK (reversal_of IS NULL OR reversal_of <> id)
    )
    ''',
    '''
    CREATE INDEX stock_movements_product_history_idx
      ON stock_movements(product_id, created_at, id)
    ''',
    '''
    CREATE INDEX stock_movements_history_idx
      ON stock_movements(created_at, id)
    ''',
    '''
    CREATE TRIGGER products_preserve_measurement
    BEFORE UPDATE OF unit, quantity_scale ON products
    WHEN (NEW.unit <> OLD.unit OR NEW.quantity_scale <> OLD.quantity_scale)
      AND EXISTS (SELECT 1 FROM stock_movements WHERE product_id = OLD.id)
    BEGIN
      SELECT RAISE(ABORT, 'Product measurement cannot change after stock movements');
    END
    ''',
    '''
    CREATE TRIGGER stock_movements_prevent_update
    BEFORE UPDATE ON stock_movements
    BEGIN
      SELECT RAISE(ABORT, 'Stock movements cannot be updated');
    END
    ''',
    '''
    CREATE TRIGGER stock_movements_prevent_delete
    BEFORE DELETE ON stock_movements
    BEGIN
      SELECT RAISE(ABORT, 'Stock movements cannot be deleted');
    END
    ''',
  ],
];
