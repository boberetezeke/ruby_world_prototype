require_relative '../../app/objects'
require_relative '../../app/migrations'
require_relative '../support/database_support'

require 'yaml'

# To run in debugger, unocomment lines marked with "debugger"
describe Obj::BankOfAmericaStore do
  let(:db_type_class) { Obj::DatabaseAdapter::SqliteDb } # debugger
  context 'db_type_all' do # debugger - change to context 'db_type_all'
    describe '#sync' do
      let(:db_test_filename) { 'test.sqlite3' } # debugger
      let(:db) { Obj::Database.new(database_adapter_class: db_type_class, filename: db_test_filename, git_path: 'test_git') }
      subject { Obj::BankOfAmericaStore.new(db, 'spec/fixtures', status_proc: ->(msg) { }) }

      before do
        allow(Obj::Database).to receive(:database_adapter).and_return(Obj::DatabaseAdapter::SqliteDb) # debugger - sqlite
        # allow(Obj::Database).to receive(:database_adapter).and_return(Obj::DatabaseAdapter::InMemoryDb) # debugger - in memory
        Obj::Setup.obj_register_classes(db, Obj::Setup.classes)
        db.connect
        Obj::Database.migrate(Obj::Setup.migrations, db)
        Obj::Setup.register_classes(db, Obj::Setup.classes)

        allow(subject).to receive(:charge_rules_base).and_return(
          [
            [['bob', 'expenses'],         /kindle/i]
          ]
        )

        db.add_obj(Obj::Tag.new('bob'))
        db.add_obj(Obj::Tag.new('expenses'))
        db.add_obj(Obj::Tag.new('entertainment'))

        subject.sync
      end

      after do
        Obj::Database.rollback(Obj::Setup.migrations, db)
      end

      it 'builds the charge objects' do
        expect(db.objs[:charge].size).to eq(5)
      end

      it 'builds the vendor objects' do
        expect(db.objs[:vendor].size).to eq(3)
      end

      it 'builds the credit_card objects' do
        expect(db.objs[:credit_card].size).to eq(1)
      end

      it 'has the correct info in the charge object' do
        # db.info
        air_bnb_charge_1 = db.objs[:charge].values.find{|bp| bp.remote_id == '24492153192717417862520'}
        air_bnb_vendor = air_bnb_charge_1.vendor
        expect(air_bnb_charge_1.amount).to eq(-386.65)
        expect(air_bnb_charge_1.import_filename).to eq('CC_July2023_4765.csv')
        expect(air_bnb_vendor.charges.size).to eq(2)
      end

      it 'tags the charges appropriately' do
        kindle_charge_1 = db.objs[:charge].values.find{|bp| bp.remote_id == '24692163192100636893179'}
        kindle_charge_2 = db.objs[:charge].values.find{|bp| bp.remote_id == '34692163192100636893179'}
        expect(kindle_charge_1.tags.map(&:name)).to match_array(['bob', 'expenses'])

        bob = db.objs[:tag].values.find{|tag| tag.name == 'bob'}
        expenses = db.objs[:tag].values.find{|tag| tag.name == 'expenses'}
        expect(bob.objs).to match_array([kindle_charge_1, kindle_charge_2])
        expect(expenses.objs).to match_array([kindle_charge_1, kindle_charge_2])
      end

      it 'changes tags if already tagged' do
        allow(subject).to receive(:charge_rules).and_return([
           Financial::ChargeRule.new(db, ['entertainment'], 'description',
                                     ->(charge) { /kindle/i.match(charge.vendor.name) })
        ])

        subject.sync

        kindle_charge = db.objs[:charge].values.find{|bp| bp.remote_id == '24692163192100636893179'}
        expect(kindle_charge.tags.map(&:name)).to match_array(['entertainment'])
      end
    end
  end
end
