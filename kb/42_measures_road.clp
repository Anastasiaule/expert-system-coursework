;;; 42_measures_road.clp — меры при дефектах покрытия, подтоплении и дорожных работах

(defrule M40-manhole-service "Открытый люк или провал — вызвать аварийную дорожную службу"
   (input (name event) (value manhole))
   =>
   (assert (recommend (measure M-ROADSERV) (priority 1)
      (reason "Дефект нужно оградить и устранить: открытый люк опасен для ТС и пешеходов"))))

(defrule M41-manhole-speed "Дефект покрытия — снизить скорость в зоне до 20 км/ч"
   (input (name event) (value manhole|flooding))
   =>
   (assert (recommend (measure M-SPEED20) (priority 1)
      (reason "Объезд дефекта или участка с водой выполняется на малой скорости"))))

(defrule M42-manhole-sign "Открытый люк в полосе — обозначить, даже если полоса формально не перекрыта"
   (input (name event) (value manhole))
   (derived (name blockage) (value none))
   =>
   (assert (recommend (measure M-SIGN) (priority 1)
      (reason "Люк не закрывает полосу целиком, но водитель должен узнать о нём заранее"))))

(defrule M43-flood-water "Подтопление — откачка воды и прочистка ливнёвки"
   (input (name event) (value flooding))
   =>
   (assert (recommend (measure M-WATER) (priority 1)
      (reason "Причина события — недостаточная пропускная способность ливневой канализации"))))

(defrule M44-flood-service "Подтопление — аварийная дорожная служба для ограждения участка"
   (input (name event) (value flooding))
   =>
   (assert (recommend (measure M-ROADSERV) (priority 2)
      (reason "Глубина воды неизвестна водителям — участок ограждается до спада воды"))))

(defrule M45-flood-local-close "Подтопление на улице с одной полосой — перекрыть проезд"
   (input (name event) (value flooding))
   (input (name lanes-total) (value 1))
   =>
   (assert (recommend (measure M-CLOSE) (priority 1)
      (reason "На однополосной проезжей части объехать подтопленный участок невозможно"))))

(defrule M46-works-plan "Дорожные работы — утвердить временную схему ОДД"
   (input (name event) (value roadworks))
   =>
   (assert (recommend (measure M-PLAN) (priority 2)
      (reason "Плановые работы выполняются только по согласованной схеме организации движения"))))

(defrule M47-works-speed "Дорожные работы с сужением — снизить скорость в зоне работ"
   (input (name event) (value roadworks))
   (derived (name blockage) (value partial|full))
   =>
   (assert (recommend (measure M-SPEED20) (priority 2)
      (reason "В зоне работ находятся рабочие и техника"))))

(defrule M48-works-night "Работы в час пик с высоким влиянием — перенести на ночь"
   (input (name event) (value roadworks))
   (input (name period) (value peak))
   (derived (name impact) (value high|critical))
   =>
   (assert (recommend (measure M-NIGHT) (priority 2)
      (reason "Плановое событие можно сдвинуть по времени: ночью интенсивность в 3–5 раз ниже"))))

(defrule M49-works-long-info "Длительные работы — заранее информировать водителей"
   (input (name event) (value roadworks))
   (input (name duration) (value long))
   =>
   (assert (recommend (measure M-INFO) (priority 2)
      (reason "О длительных плановых работах сообщают заранее, чтобы водители сменили маршрут"))))
