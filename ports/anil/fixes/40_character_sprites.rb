# Añil sets every property of every overworld character's sprite, and of the
# sprite of its shadow (the Overworld Shadows EX script), on every frame,
# mostly to what is already there: some 25 calls into the engine a character,
# each about a microsecond on the R36S, a few of them several (a bitmap is
# type-checked, a source rect or tone looked up by name). A town has 50 to 70
# characters. Now a property already holding the value is not set again,
# and each sprite keeps its source rect and tone at hand; everything else
# the updates do stays, in the same order, so the sprites end every frame as
# they did.
module R36S
  module CharacterSprites
    # The game's methods the fix replaces or relies on, as instructions_crc
    # sees them: Añil's Sprite_Character#update (which Sprite_DynamicShadows
    # renamed shadow_update) and #visible=, Sprite_Reflection#visible=, and
    # Overworld Shadows EX's Sprite_OWShadow#update
    STOCK = [["Sprite_Character", :shadow_update, 0x20b86789],
             ["Sprite_Character", :visible=, 0x3d4e00b5],
             ["Sprite_Reflection", :visible=, 0x3cff8c6f],
             ["Sprite_OWShadow", :update, 0x04bf7f20]].freeze
    REGULAR_TONE = /regulartone/i

    # A sprite's source rect and tone are the same objects all its life
    def src_rect
      disposed? ? super : (@r36s_src_rect ||= super)
    end

    def tone
      disposed? ? super : (@r36s_tone ||= super)
    end

    def bitmap=(value)
      super
      @r36s_bitmap = value
    end

    # Añil's Sprite_Character#update. super was RPG::Sprite#update.
    def shadow_update
      return if @character.is_a?(Game_Event) && !@character.should_update?
      RPG_SPRITE_UPDATE.bind_call(self)
      refresh_graphic
      return if !@charbitmap
      @charbitmap.update if @charbitmapAnimated
      bushdepth = @character.bush_depth
      if bushdepth == 0
        bitmap = (@charbitmapAnimated) ? @charbitmap.bitmap : @charbitmap
      else
        @bushbitmap = BushBitmap.new(@charbitmap, (@tile_id >= 384), bushdepth) if !@bushbitmap
        bitmap = @bushbitmap.bitmap
      end
      self.bitmap = bitmap unless bitmap && bitmap.equal?(@r36s_bitmap)
      # visible= also shows or hides the reflection, which is shown below
      # whatever this sets
      visible = !@character.transparent
      self.visible = visible if self.visible != visible
      if @tile_id == 0
        sx = @character.pattern * @cw
        sy = ((@character.direction - 2) / 2) * @ch
        self.src_rect.set(sx, sy, @cw, @ch)
        # Set once: Añil set it, then took the bob height from it
        oy = (@spriteoffset rescue false) ? @ch - 16 : @ch
        self.oy = oy - @character.bob_height
      end
      if visible
        if @character.is_a?(Game_Event) && @character.name.match?(REGULAR_TONE)
          self.tone.set(0, 0, 0, 0)
        else
          pbDayNightTint(self)
        end
      end
      this_x = @character.screen_x
      this_x = ((this_x - (Graphics.width / 2)) * TilemapRenderer::ZOOM_X) + (Graphics.width / 2) if TilemapRenderer::ZOOM_X != 1
      self.x = this_x
      this_y = @character.screen_y
      this_y = ((this_y - (Graphics.height / 2)) * TilemapRenderer::ZOOM_Y) + (Graphics.height / 2) if TilemapRenderer::ZOOM_Y != 1
      self.y = this_y
      self.z = @character.screen_z(@ch)
      self.opacity = @character.opacity
      self.blend_type = @character.blend_type
      if @character.animation_id != 0
        animation = $data_animations[@character.animation_id]
        animation(animation, true)
        @character.animation_id = 0
      end
      unless MAPAS_SIN_REFLEJO.include?($game_map.map_id)
        @reflection&.visible = true
        @reflection&.update
      else
        @reflection&.visible = true
      end
      @surfbase&.update
    end
  end

  # Overworld Shadows EX's Sprite_OWShadow#update. Nothing but it, and
  # jump_sprite, sets the shadow's sprite, so what it set last is still
  # there.
  module OWShadowSprite
    def update
      sprite = @sprite
      if !sprite || !sprite.equal?(@r36s_set) || disposed? || !$scene.is_a?(Scene_Map) || @event.jumping?
        super
        r36s_remember
        return
      end
      shadow = @ow_shadow_bitmap
      shadow.update
      bitmap = shadow.bitmap
      sprite.bitmap = @r36s_bitmap = bitmap unless bitmap.equal?(@r36s_bitmap)
      x = @rsprite.x
      sprite.x = @r36s_x = x unless x == @r36s_x
      y = @rsprite.y
      sprite.y = @r36s_y = y unless y == @r36s_y
      ox = shadow.width / 2
      sprite.ox = @r36s_ox = ox unless ox == @r36s_ox
      oy = shadow.height - 2
      sprite.oy = @r36s_oy = oy unless oy == @r36s_oy
      z = @event.screen_z(shadow.height) - 1
      sprite.z = @r36s_z = z unless z == @r36s_z
      zoom_x = @rsprite.zoom_x
      sprite.zoom_x = @r36s_zoom_x = zoom_x unless zoom_x == @r36s_zoom_x
      zoom_y = @rsprite.zoom_y
      sprite.zoom_y = @r36s_zoom_y = zoom_y unless zoom_y == @r36s_zoom_y
      opacity = @rsprite.opacity
      sprite.opacity = @r36s_opacity = opacity unless opacity == @r36s_opacity
      visible = @rsprite.visible && @event.shows_shadow?
      sprite.visible = @r36s_visible = visible unless visible == @r36s_visible
    end

    private

    # What the shadow's sprite holds after a full update; after a jump
    # (jump_sprite) or none, the next update is full again
    def r36s_remember
      sprite = @sprite
      @r36s_set = nil
      return if !sprite || disposed? || sprite.disposed? || !$scene.is_a?(Scene_Map) || @event.jumping?
      @r36s_bitmap = sprite.bitmap
      @r36s_x = sprite.x
      @r36s_y = sprite.y
      @r36s_ox = sprite.ox
      @r36s_oy = sprite.oy
      @r36s_z = sprite.z
      @r36s_zoom_x = sprite.zoom_x
      @r36s_zoom_y = sprite.zoom_y
      @r36s_opacity = sprite.opacity
      @r36s_visible = sprite.visible
      @r36s_set = sprite
    end
  end
end

begin
  differ = R36S::CharacterSprites::STOCK.filter_map do |owner_name, m, crc|
    owner = Object.const_get(owner_name) if Object.const_defined?(owner_name)
    next if owner && owner.instance_method(m).owner == owner && R36S.instructions_crc(owner, m) == crc
    "#{owner_name}##{m}"
  end
  # The engine's own getters and setters, which change nothing when given
  # what is there
  if differ.empty?
    differ += %i[bitmap= src_rect tone visible oy=].reject do |m|
      Sprite_Character.instance_method(m).source_location.nil?
    end.map { |m| "Sprite_Character##{m}" }
    differ += %i[bitmap= x= y= ox= oy= z= zoom_x= zoom_y= opacity= visible=
                 bitmap x y ox oy z zoom_x zoom_y opacity visible].reject do |m|
      Sprite.instance_method(m).source_location.nil?
    end.map { |m| "Sprite##{m}" }
  end
rescue NameError => e
  differ = [e.message]
end

if differ.empty?
  R36S::CharacterSprites.const_set(:RPG_SPRITE_UPDATE, RPG::Sprite.instance_method(:update))
  Sprite_Character.prepend(R36S::CharacterSprites)
  Sprite_OWShadow.prepend(R36S::OWShadowSprite)
  R36S.log("character sprites fix applied")
else
  R36S.log("character sprites fix skipped: #{differ.join(', ')} differ")
end
