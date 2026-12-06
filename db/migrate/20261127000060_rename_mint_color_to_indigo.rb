class RenameMintColorToIndigo < ActiveRecord::Migration[8.1]
  def up
    %i[task_statuses task_categories labels].each do |table|
      execute "UPDATE #{table} SET color = 'indigo' WHERE color = 'mint'"
    end
    change_column_default :task_categories, :color, from: "mint", to: "indigo"
  end

  def down
    %i[task_statuses task_categories labels].each do |table|
      execute "UPDATE #{table} SET color = 'mint' WHERE color = 'indigo'"
    end
    change_column_default :task_categories, :color, from: "indigo", to: "mint"
  end
end
