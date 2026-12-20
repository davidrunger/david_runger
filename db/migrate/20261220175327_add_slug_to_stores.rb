class AddSlugToStores < ActiveRecord::Migration[8.1]
  def up
    add_column :stores, :slug, :string

    MigrationStore.reset_column_information
    MigrationStore.record_timestamps = false
    MigrationStore.find_each do |store|
      store.update!(slug: store.name.parameterize)
    end

    change_column_null :stores, :slug, false
    add_index :stores, %i[user_id slug], unique: true
  end

  def down
    remove_index :stores, column: %i[user_id slug]
    remove_column :stores, :slug
  end

  class MigrationStore < ActiveRecord::Base
    self.table_name = 'stores'
  end
end
