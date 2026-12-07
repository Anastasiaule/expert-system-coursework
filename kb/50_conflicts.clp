;;; 50_conflicts.clp — разрешение конфликтов между рекомендациями (салиентность -50)

(defrule K01-close-vs-merge "При полном перекрытии сужение со слиянием не нужно"
   (declare (salience -50))
   (recommend (measure M-CLOSE))
   ?r <- (recommend (measure M-MERGE))
   =>
   (retract ?r)
   (assert (suppressed (measure M-MERGE) (reason "Участок перекрывается полностью"))))

(defrule K02-manual-vs-flash "Ручное регулирование отменяет режим жёлтого мигания"
   (declare (salience -50))
   (recommend (measure M-MANUAL))
   ?r <- (recommend (measure M-SIGNAL-FLASH))
   =>
   (retract ?r)
   (assert (suppressed (measure M-SIGNAL-FLASH) (reason "Назначено ручное регулирование"))))

(defrule K03-failure-vs-green "При отказе светофора корректировать его режим невозможно"
   (declare (salience -50))
   (input (name event) (value signal-failure))
   ?r <- (recommend (measure M-SIGNAL-GREEN))
   =>
   (retract ?r)
   (assert (suppressed (measure M-SIGNAL-GREEN) (reason "Светофорный объект неисправен"))))

(defrule K04-victims-vs-clear "При пострадавших ТС перемещать нельзя (страховочное правило)"
   (declare (salience -50))
   (input (name victims) (value yes))
   ?r <- (recommend (measure M-CLEAR))
   =>
   (retract ?r)
   (assert (suppressed (measure M-CLEAR) (reason "Есть пострадавшие — положение ТС фиксирует ДПС"))))
