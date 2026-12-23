require_relative '../../app/objects/obj'
require_relative '../../app/objects/obj/id'
require_relative '../../app/objects/obj/changes'
require_relative '../../app/objects/obj/change'
require_relative '../../app/objects/database'
require_relative '../../app/objects/database_adapter/in_memory_db'
require_relative '../../app/objects/database_adapter/sqlite_db'
require_relative '../../app/objects/database_adapter/sqlite_relationship'
require_relative '../../app/migrations'
require 'yaml'

class Obj::A < Obj
  type_sym :a
  has_many :bs, :b, :a_id, inverse_of: :a
  def initialize(x, y)
    super(:a, {x: x, y: y})
  end
end

class Obj::B < Obj
  type_sym :b
  belongs_to :a, :a_id, inverse_of: :bs
  def initialize(z)
    super(:b, {z: z})
  end
end

# Tagging
class Obj::C < Obj
  type_sym :c
  belongs_to :b, :b_id, inverse_of: :cs
  belongs_to :dable, :dable_id, polymorphic: true, inverse_of: :cs
  def initialize(x)
    super(:c, {x: x})
  end
end

# Taggable #1
class Obj::D1 < Obj
  type_sym :d1
  has_many :cs, :c, :dable_id, as: :dable
  has_many :bs, :b, nil, through: :cs,
           through_next: :b, through_back: :dable, through_type_sym: :c
  def initialize(y)
    super(:d1, {y: y})
  end
end

# Taggable #2
class Obj::D2 < Obj
  type_sym :d2
  has_many :cs, :c, :dable_id, as: :dable
  has_many :bs, :b, nil, through: :cs,
           through_next: :b, through_back: :dable, through_type_sym: :c
  def initialize(z)
    super(:d2, {z: z})
  end
end

class Obj::E < Obj
  type_sym :e
  has_many :fs, :f, :e_id, inverse_of: :e
  has_many :gs, nil, nil, through: :fs, through_next: :g, through_back: :e, through_type_sym: :f

  def initialize(e)
    super(:e, {e: e})
  end
end

# join table
class Obj::F < Obj
  type_sym :f
  belongs_to :e, :e_id, inverse_of: :fs
  belongs_to :g, :g_id, inverse_of: :fs

  def initialize(f)
    super(:f, {f: f})
  end
end

class Obj::G < Obj
  type_sym :g
  has_many :fs, :f, :g_id, inverse_of: :g
  has_many :es, nil, nil, through: :fs, through_next: :e, through_back: :g, through_type_sym: :f

  def initialize(g)
    super(:g, {g: g})
  end
end

class CreateA
  def self.up(database)
    database.create_table(:a, {x: :string})
  end

  def self.down(database)
    database.drop_table(:a)
  end
end

class CreateB
  def self.up(database)
    database.create_table(:b, {z: :integer, a_id: :integer})
  end

  def self.down(database)
    database.drop_table(:b)
  end
end

class CreateC
  def self.up(database)
    database.create_table(:c, {x: :integer, b_id: :integer, dable_id: :integer, dable_type: :string})
  end

  def self.down(database)
    database.drop_table(:c)
  end
end

class CreateD1
  def self.up(database)
    database.create_table(:d1, {y: :integer, c_id: :integer})
  end

  def self.down(database)
    database.drop_table(:d1)
  end
end

class CreateD2
  def self.up(database)
    database.create_table(:d2, {z: :integer, c_id: :integer})
  end

  def self.down(database)
    database.drop_table(:d2)
  end
end

class CreateE
  def self.up(database)
    database.create_table(:e, {e: :integer, c_id: :integer})
  end

  def self.down(database)
    database.drop_table(:e)
  end
end

class CreateF
  def self.up(database)
    database.create_table(:f, {f: :integer, e_id: :integer, g_id: :integer})
  end

  def self.down(database)
    database.drop_table(:f)
  end
end

class CreateG
  def self.up(database)
    database.create_table(:g, {g: :integer})
  end

  def self.down(database)
    database.drop_table(:g)
  end
end


class CreateA2
  def self.up(database)
    database.add_column(:a, :y, :string)
  end

  def self.down(database)
    database.remove_column(:a, :y)
  end
end

describe Obj::Database do
  context 'when using in memory database' do
    subject {
      Obj::Database.new(database_adapter_class: database_adapter_class, git_path: 'test_git')
    }

    let(:database_adapter_class) { Obj::DatabaseAdapter::InMemoryDb }

    context 'when loading after save' do
      let(:database) { described_class.load_or_reload(nil, database_filename: 'test_db.yml', git_path: 'test_git') }
      before do
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)
        b.a = a

        e = Obj::E.new(1)
        f = Obj::F.new(2)
        g = Obj::G.new(3)
        f.e = e
        f.g = g

        subject.add_obj(a)
        subject.add_obj(b)
        subject.add_obj(e)
        subject.add_obj(f)
        subject.add_obj(g)

        subject.save
      end

      it 'has_many / belongs_to relationships reload correctly' do
        a2 = database.objs[:a].values.first

        expect(a2.bs.to_a.size).to eq(1)
        expect(a2.bs.to_a.first.z).to eq(3)
      end

      it 'has_many through relationship' do
        e2 = database.objs[:e].values.first
        g2 = database.objs[:g].values.first

        expect(e2.gs).to eq([g2])
        expect(g2.es).to eq([e2])
      end
    end
  end

  context 'when using in sqlite database' do
    subject {
      Obj::Database.new(database_adapter_class: database_adapter_class, filename: 'test.sqlite3', git_path: 'test_git')
    }

    let(:database_adapter_class) { Obj::DatabaseAdapter::SqliteDb }
    before do
      # allow(Obj::Database).to receive(:database_adapter).and_return(Obj::DatabaseAdapter::SqliteDb)
      Obj.register_class(Obj::A)
      Obj.register_class(Obj::B)
      Obj.register_class(Obj::C)
      Obj.register_class(Obj::D1)
      Obj.register_class(Obj::D2)
      Obj.register_class(Obj::E)
      Obj.register_class(Obj::F)
      Obj.register_class(Obj::G)
      subject.connect
      Obj::Database.migrate([
          CreateA, CreateB, CreateC, CreateD1, CreateD2, CreateE, CreateF, CreateG, CreateA2
        ], subject)
    end

    after do
      Obj::Database.rollback([
        CreateA, CreateB, CreateC, CreateD1, CreateD2, CreateE, CreateF, CreateG, CreateA2
      ], subject)
      system("rm -rf test_git")
      system("rm -rf test_git_clone")
    end

    #
    # class SequelA < Sequel::Model(:a)
    #   one_to_many :sequel_bs, key: :a_id
    # end
    # class SequelB < Sequel::Model(:b)
    #   many_to_one :sequel_a, key: :a_id
    # end
    # SequelA.all.first.sequel_bs
    # SequelB.all.first.sequel_a
    #
    # like a relation, append _dataset
    #
    # SequelA.all.first.sequel_bs_dataset.where(z: '3').to_a
    #
    context 'when loading after save' do
      before do
        subject.register_class(Obj::A)
        subject.register_class(Obj::B)
        subject.register_class(Obj::C)
        subject.register_class(Obj::D1)
        subject.register_class(Obj::D2)
        subject.register_class(Obj::E)
        subject.register_class(Obj::F)
        subject.register_class(Obj::G)
      end

      it 'saves only a on the main branch and then switches to another branch' do
        a = Obj::A.new(1,2)
        subject.add_obj(a)
        a = Obj::A.new(3,4)
        subject.add_obj(a)

        a.x = 5
        subject.update_obj(a)

        subject.save

        a2 = subject.find_by(:a, {id: a})
        expect(a2.db_guid).not_to be_empty
        expect(a2.db_git_repo).to eq(File.expand_path('test_git'))
        expect(a2.db_branch).to eq('main')

        git_base_clone = subject.git_base.clone('test_git_clone', 'bin')
        subject.switch_to_git_base(git_base_clone)

        a2 = subject.find_by(:a, {id: a})
        expect(a2.db_git_repo).to eq(File.expand_path('test_git_clone'))
        expect(a2.db_branch).to eq('main')
      end

      it 'saves only a' do
        a = Obj::A.new(1,2)
        subject.add_obj(a)

        subject.save

        a2 = subject.find_by(:a, {id: a})

        expect(a2.x).to eq('1')
        history = a2.history
        expect(history.size).to eq(3)

        x_history = history.find{|h| h.sym == :x}
        y_history = history.find{|h| h.sym == :y}
        id_history = history.find{|h| h.sym == :id}

        expect(x_history.old_value).to eq(nil)
        expect(x_history.new_value).to eq(1)
        expect(y_history.old_value).to eq(nil)
        expect(y_history.new_value).to eq(2)
        expect(id_history.old_value).to eq(nil)
        expect(id_history.new_value).to eq(a2.db_guid)
        # puts "at end of 'saves only a'"
      end

      it 'loads and saves a then b' do
        # puts "at beginning of 'loads and saves a then b'"
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)

        b.a = a

        subject.add_obj(a)
        subject.add_obj(b)

        subject.save

        a2 = subject.find_by(:a, {id: a})

        expect(a2.bs.to_a.size).to eq(1)
        expect(a2.bs.to_a.first.z).to eq(3)
        # puts "at end of 'loads and saves a then b'"
      end

      it 'loads and saves b then a' do
        # puts "at beginning of 'loads and saves b then a'"
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)

        b.a = a

        subject.add_obj(b)
        subject.add_obj(a)

        subject.save

        a2 = subject.find_by(:a, {id: a})

        expect(a2.bs.to_a.size).to eq(1)
        expect(a2.bs.to_a.first.z).to eq(3)
        # puts "at end of 'loads and saves b then a'"
      end

      it 'creates a and b related, then update b and make sure relationship with a is still there' do
        # puts "at beginning of 'loads and saves b then a'"
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)

        b.a = a

        subject.add_obj(b)
        subject.add_obj(a)

        subject.save

        b2 = subject.find_by(:b, {id: b})
        expect(b2.a).to eq(a)

        b_history = b2.history

        b2.z = 4
        b2.save

        b3 = subject.find_by(:b, {id: b})
        expect(b3.a).to eq(a)

        b_history = b3.history
        expect(b_history.size).to eq(4)
        expect(b_history[0..2].map(&:git_commit).uniq.size).to eq(1)
        expect(b_history[0..2].map(&:sym)).to match_array([:z, :id, :a_id])
        expect(b_history[3].git_commit).not_to eq(b_history[0].git_commit)
        expect(b_history[3].sym).to eq(:z)
        expect(b_history[3].old_value).to eq(3)
        expect(b_history[3].new_value).to eq(4)
      end

      it 'creates a and b related, then updates b with a new a' do
        # puts "at beginning of 'loads and saves b then a'"
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)

        b.a = a

        subject.add_obj(b)
        subject.add_obj(a)

        subject.save

        b2 = subject.find_by(:b, {id: b})
        expect(b2.a).to eq(a)

        a2 = Obj::A.new(4,5)
        b2.a  = a2
        b2.save

        b3 = subject.find_by(:b, {id: b})
        expect(b3.a).to eq(a2)
      end

      it 'creates a and b related, then updates b with a new a using id' do
        # puts "at beginning of 'loads and saves b then a'"
        a = Obj::A.new(1,2)
        b = Obj::B.new(3)

        subject.add_obj(a)

        b.a = a

        subject.add_obj(b)

        subject.save

        b2 = subject.find_by(:b, {id: b})
        expect(b2.a).to eq(a)

        a2 = Obj::A.new(4,5)
        b2.a  = a2
        b2.save

        b3 = subject.find_by(:b, {id: b})
        expect(b3.a).to eq(a2)
      end

      it 'does handle many through' do
        e = Obj::E.new(1)
        f = Obj::F.new(2)
        g = Obj::G.new(3)
        f.e = e
        f.g = g

        subject.add_obj(e)
        subject.add_obj(f)
        subject.add_obj(g)

        subject.save

        e2 = subject.find_by(:e, {id: e})
        f2 = subject.find_by(:f, {id: f})
        g2 = subject.find_by(:g, {id: g})

        expect(e2.fs).to eq([f2])
        expect(g2.fs).to eq([f2])
        expect(e2.gs).to eq([g2])
        expect(g2.es).to eq([e2])
      end
    end
  end
end
