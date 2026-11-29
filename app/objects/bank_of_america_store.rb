require 'csv'
require 'time'

class Obj::BankOfAmericaStore < Obj::Store
  def initialize(db, directory, status_proc: ->(str){ puts str })
    super(status_proc: status_proc)
    @db = db
    @directory = directory
    @no_matches = {}
  end

  def sync
    # puts "directory: #{@directory}"
    Dir["#{@directory}/*"].each do|fn|
      m = /\/CC_(((\w+)(\d+))|(currentTransaction))_(\d+)/.match(fn)
      next unless m

      @status_proc.call("processing file: #{fn}")

      last_four_digits = m[6]

      lines = CSV.readlines(fn, headers: true)
      charges = lines.map do |row|
        remote_id = row['Reference Number']
        posted_date = row['Posted Date']
        next if remote_id.nil? || posted_date.nil?

        date = Time.strptime(posted_date, '%m/%d/%Y').to_date
        vendor_name = row['Payee']
        vendor_address = row['Address']
        amount = row['Amount'].to_f
        charge = Obj::Charge.new(remote_id, amount, date, File.basename(fn))
        charge.vendor = Obj::Vendor.new(vendor_name, vendor_address)
        charge.credit_card = Obj::CreditCard.new(last_four_digits)
        charge
      end.reject(&:nil?)

      create_tags
      create_charges(charges, status_proc: status_proc)
    end
    nil
  end

  def charge_rules_base
    Financial::BankOfAmericaChargeRules.rules
  end

  def create_tags
    charge_rules_base.each do |charge_rule_base|
      charge_rule_base[0].each do |tag_name|
        tag = @db.find_by(:tag, {name: tag_name})
        @db.add_obj(Obj::Tag.new(tag_name)) unless tag
      end
    end
  end

  def create_charges(charges, update_charge: false, status_proc: ->(str){})
    charges.each do |charge|
      # debug("processing charge #{charge.remote_id}", on: true)
      # debug_on_if(charge.remote_id == '24492166172100013826700') do
        db_charge = find_or_add_charge(charge)

        db_vendor = find_or_add_vendor(charge.vendor) if charge.vendor
        db_credit_card = find_or_add_credit_card(charge.credit_card) if charge.credit_card

        db_charge.vendor = db_vendor
        db_charge.credit_card = db_credit_card
        db_charge.update(charge, update_belongs_tos: false)

        update_description(db_charge, db_vendor)
        tag_charge(db_charge)
      # end
    end
  end

  def charge_rules
    @charge_rules ||= charge_rules_base.map do |charge_rule|
      tags = charge_rule[0]
      regex = charge_rule[1]
      options = charge_rule[2]
      description = options&.fetch(:description, nil)
      price_range = options&.fetch(:price_range, nil)
      Financial::ChargeRule.new(
        @db,
        tags,
        description,
        ->(charge) {
          m = regex.match(charge.vendor.name.gsub(/'/, ''))
          if price_range
            m && price_range.include?(charge.amount)
          else
            m
          end
        }
      )
    end
  end

  def update_description(charge, vendor)
    matched = false
    charge_rules.each do |charge_rule|
      if charge_rule.match?(charge)
        charge.description = charge_rule.description || vendor.name
        matched = true
        break
      else
      end
    end

    if !matched && !@no_matches[charge.remote_id]
      @no_matches[charge.remote_id] = true
      @status_proc.call("can't find description for charge: #{charge.posted_date.strftime('%m/%d/%Y')}:#{charge.remote_id}: #{charge.amount} (#{vendor.name})")
    end
  end

  def tag_charge(db_charge)
    charge_rules.each do |charge_rule|
      if charge_rule.match?(db_charge)
        debug "tag_charge: #{db_charge.remote_id}"

        debug "charge_rule.tags = #{charge_rule.tags.map{|t| [t.name, t.id, t.db_id]}}"
        debug "db_charge.tags = #{db_charge.tags.map{|t| [t.name, t.id, t.db_id]}}"

        if_debug_on do
          # binding.irb
        end

        tags_to_add = charge_rule.tags - db_charge.tags
        tags_to_remove = db_charge.tags - charge_rule.tags

        debug "tags_to_add: #{tags_to_add}"
        debug "tags_to_remove: #{tags_to_remove}"

        remove_tags(tags_to_remove, db_charge)
        find_or_add_tags(tags_to_add, db_charge)
        return
      end
    end
  end

  def find_or_add_tags(tags, db_charge)
    tags.each do |tag|
      tagging = Obj::Tagging.new
      tagging.tag = tag
      tagging.taggable = db_charge

      debug "adding tag: #{tag.name} to charge: #{db_charge.remote_id}"

      @db.add_obj(tagging)
    end
  end

  def remove_tags(tags, db_charge)
    tags.each do |tag|
      # tagging = @db.find_by(:tagging, {tag_id: tag.id, taggable_type: :charge, taggable_id: db_charge.id})
      tagging = @db.find_by(:tagging, {tag: tag, taggable_type: :charge, taggable: db_charge})

      debug "removing tagging: #{tagging.tag.name}"

      @db.rem_obj(tagging)
      tagging.tag = nil
      tagging.taggable = nil
    end
  end

  def find_or_add_charge(charge)
    db_charge = @db.find_by(:charge, { remote_id: charge.remote_id} )
    return db_charge if db_charge

    debug "creating charge: #{charge}"
    charge_dup = charge.dup
    charge_dup.vendor = nil
    charge_dup.credit_card = nil
    @db.add_obj(charge_dup)
  end

  def find_or_add_vendor(vendor)
    db_vendor = @db.find_by(:vendor, { name: vendor.name} )
    return db_vendor if db_vendor

    debug "creating vendor: #{vendor}"
    @db.add_obj(vendor.dup)
  end

  def find_or_add_credit_card(credit_card)
    db_credit_card = @db.find_by(:credit_card, { last_four_digits: credit_card.last_four_digits} )
    return db_credit_card if db_credit_card

    debug "creating credit card: #{credit_card}"
    @db.add_obj(credit_card.dup)
  end

  def if_debug_on
    yield if @debug_on
  end

  def debug_on_if(condition)
    if condition
      @debug_on = true
      yield
      @debug_on = false
    else
      yield
    end
  end

  def debug(str, on: false)
    if @debug_on || on
      puts str
    end
  end
end


