# Añil's trainer bars (the screen edges darken when a trainer can see you)
# repainted both bars on every frame while a trainer was in range, even when
# their darkness had not changed: two bitmap fills, each a render-target
# switch on the GPU. Now they are repainted only when the darkness changes;
# the bars look the same. The per-frame trainer scan is kept: throttling it
# changed when the bars slide in and out.
module R36S
  module TrainerBarsPaint
    def create(distance)
      return if @created && distance == @r36s_painted
      super
      @r36s_painted = distance
    end
  end
end

if defined?(TrainerSensor) && TrainerSensor.respond_to?(:create)
  TrainerSensor.singleton_class.prepend(R36S::TrainerBarsPaint)
  R36S.log("trainer bars fix applied")
else
  R36S.log("trainer bars fix skipped: bars disabled or changed")
end

# The profiler times the bars' update, the trainer scan included
R36S.profile { |p| p.wrap(Object, :update_trainer_bars, :trainer_bars) }
