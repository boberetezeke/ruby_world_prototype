require 'git_base'

class Obj::Database
  attr_accessor :tag_context, :database_adapter, :database_adapter_class, :git_base

  def self.database_adapter
    Obj::DatabaseAdapter::InMemoryDb
  end

  def self.migrate(all_migrations, database)
    database.database_adapter_class.migrate(all_migrations, database)
  end

  def self.rollback(all_migrations, database)
    database.database_adapter_class.rollback(all_migrations, database)
  end

  def self.create_table(table_name, attrs_and_types)
    database_adapter.create_table(table_name, attrs_and_types)
  end

  def self.load_or_reload(database, database_filename: nil, git_path: nil)
    if database
      database.database_adapter_class.load_or_reload(database, database.database_adapter)
    else
      database = self.new(database_adapter_class: database_adapter_for(database_filename), filename: database_filename, git_path: git_path)
    end

    database
  end

  def self.database_adapter_for(database_filename)
    if database_filename =~ /\.sqlite3$/
      return Obj::DatabaseAdapter::SqliteDb
    elsif database_filename =~ /\.yml/
      return Obj::DatabaseAdapter::InMemoryDb
    else
      raise "invalid database type based on filename: #{database_filename}"
    end
  end

  def self.read
    database_adapter.read
  end

  attr_reader :filename

  def initialize(database_adapter_class: nil, filename: nil, git_path: nil)
    @tag_context = 'tag'
    @database_adapter_class = database_adapter_class
    @database_adapter = @database_adapter_class.load_or_reload(self, @database_adapter)
    if git_path
      @git_base = GitBase::Database.new(git_path, 'bin') do |git_base|
        git_base.write_empty_commit
        git_base.tag('last-sync')
      end
    end
    @filename = filename
  end

  def info
    @database_adapter.info
  end

  def setup(setup_klass, db)
    self.class.migrate(setup_klass.migrations, db)
    setup_klass.classes.each {|klass| register_class(klass)}
  end

  def register_class(obj_class)
    Obj.register_class(obj_class)
    @database_adapter.register_class(obj_class)
  end

  def changes_for_obj(obj)
    changes = []
    if @git_base
      changes = @git_base.history(object_guid: obj.object_guid).entries.map do |entry|
        entry.changes_summary.changes.map do |sym, change|
          Obj::Change.new(sym, change.old_value, change.new_value, time: entry.time, git_commit: entry.sha)
        end
      end.flatten
    end

    changes
  end

  def serialize
    @database_adapter.serialize
  end

  def deserialize(yml)
    @database_adapter.deserialize(yml)
  end

  def create_table(*args)
    @database_adapter.create_table(*args)
  end

  def drop_table(*args)
    @database_adapter.drop_table(*args)
  end

  def add_column(*args)
    @database_adapter.add_column(*args)
  end

  def remove_column(*args)
    @database_adapter.remove_column(*args)
  end

  def git_clone(path)
    unless git_base_exists?(path)
      if @git_base.clone(path, 'bin')
        @database_adapter.new_git_base(path)
        @git_base.tag('last-sync')
      else
        raise "Failed to clone git repository at #{path}"
      end
    end
  end

  def switch_to_git_base(git_base)
    @git_base = git_base
    @git_base.history(since: 'last-sync').entries(combined: true).reverse.each do |entry|
      if entry.changes_summary.is_new_object
        new_object_from_git(entry)
      else
        update_object_from_git(entry)
      end
    end
  end

  def new_object_from_git(entry)
    changes_summary = entry.changes_summary
    klass = Obj.classes[changes_summary.object_guid.class_name.to_sym]
    obj = klass.allocate
    attrs = changes_summary.changes.map do |k, change|
      [k, change.new_value]
    end.to_h
    # attrs = sequel_obj.values.reject{|k,_| k == :id || k == :_guid || k == :_git_repo || k == :_branch}
    # translate_polymorphic_values(klass, attrs)
    obj.reset(type_sym, SecureRandom.hex, attrs, track_changes: false)
    add_obj(obj)
  end

  def update_object_from_git(entry)
    changes_summary = entry.changes_summary
    klass = Obj.classes[changes_summary.object_guid.class_name.to_sym]
    obj = find_by(klass.type_sym, {id: changes_summary.object_guid.id}, git_attrs: {git_repo: changes_summary.object_guid.git_repo, branch: changes_summary.object_guid.branch})
    if obj
      changes_summary.changes.each do |k, change|
        obj.attrs[k] = change.new_value
      end
      update_obj(obj)
    else
      raise "Object not found for update: #{changes_summary.object_guid}"
    end
  end

  def tag_context
    @tag_context
  end

  def unsaved?
    @database_adapter.unsaved?
  end

  def save
    @database_adapter.write
  end

  def objs
    @database_adapter.objs
  end

  def add_obj(obj)
    obj.set_git_info(@git_base.base_directory, @git_base.branch_name) if @git_base
    if @database_adapter.add_obj(obj)
      if @git_base
        @git_base.update(obj.object_guid, git_attrs(obj))
      end
    end
    obj
  end

  def rem_obj(obj)
    @database_adapter.rem_obj(obj)
    if @git_base
      @git_base.delete(obj.object_guid)
    end
  end

  def update_obj(obj)
    if @database_adapter.update_obj(obj)
      if @git_base
        @git_base.update(obj.object_guid, git_attrs(obj))
      end
    end
  end

  def git_attrs(obj)
    attrs = obj.attrs.map do |k, v|
      if k.to_s =~ /^(.*)_id$/ && obj.is_foreign_key?(k)
        [k, obj.send("#{$1}_guid").to_s]
      elsif k.to_s =~ /^(.*)_guid$/
        nil
      elsif k == :_branch
        nil
      else
        [k, v]
      end
    end.compact.to_h

    attrs.merge(id: obj.db_guid.to_s)
  end

  def where_by(type_sym, finder_hash, git_attrs: nil)
    @database_adapter.where_by(type_sym, finder_hash, git_attrs || current_git_attrs)
  end

  def find_by(type_sym, finder_hash, git_attrs: nil)
    @database_adapter.find_by(type_sym, finder_hash, git_attrs || current_git_attrs)
  end

  def current_git_attrs
    if @git_base
      {
        git_repo: @git_base.base_directory,
        branch: @git_base.branch_name
      }
    else
      {}
    end
  end

  def inspect
    @database_adapter.inspect
  end

  def connect
    @database_adapter.connect
  end

  def disconnect
    @database_adapter.disconnect
  end

  def unlink
    @database_adapter.unlink
  end

  def migrations_applied
    @database_adapter.migrations_applied
  end

  def method_missing(sym, *args)
    if sym.to_s =~ /(.*)s/
      sym = $1.to_sym
    else
      return nil
    end

    @database_adapter.objs[sym]
  end
end
