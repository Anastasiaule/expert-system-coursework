;;; 40_measures_common.clp — общие меры, не зависящие от типа события (салиентность 0)

(defrule M01-sign "Препятствие на проезжей части обозначается до прибытия служб"
   (derived (name blockage) (value partial|full))
   (input (name event) (value ~emergency&~signal-failure))
   =>
   (assert (recommend (measure M-SIGN) (priority 1)
      (reason "На проезжей части препятствие — его нужно обозначить, чтобы исключить наезд"))))

(defrule M02-speed-risk "Высокий риск вторичных ДТП — ограничить скорость на подходе"
   (derived (name risk) (value high))
   (derived (name blockage) (value partial|full))
   =>
   (assert (recommend (measure M-SPEED) (priority 1)
      (reason "Снижение скорости на подходе сокращает тормозной путь перед препятствием"))))

(defrule M03-merge "Часть полос заблокирована — организовать сужение со слиянием"
   (derived (name blockage) (value partial))
   =>
   (assert (recommend (measure M-MERGE) (priority 2)
      (reason "Заблаговременное слияние «застёжкой» снижает потери пропускной способности"))))

(defrule M04-close "Все полосы направления заблокированы — перекрыть участок"
   (derived (name blockage) (value full))
   =>
   (assert (recommend (measure M-CLOSE) (priority 1)
      (reason "Проезд по направлению невозможен — участок закрывается"))))

(defrule M05-detour "Требуется перераспределение потока — организовать объезд"
   (derived (name redistribution) (value detour))
   =>
   (assert (recommend (measure M-DETOUR) (priority 2)
      (reason "Затор при наличии альтернативного маршрута — часть потока уводится в объезд"))))

(defrule M06-detour-signal "При объезде скорректировать светофоры на его маршруте"
   (derived (name redistribution) (value detour))
   (input (name asudd) (value yes))
   =>
   (assert (recommend (measure M-SIGNAL-GREEN) (priority 2)
      (reason "Объезд принимает дополнительный поток — ему нужна увеличенная зелёная фаза"))))

(defrule M07-manual-nodetour "Объезда нет при высоком влиянии — регулировщик на подходах"
   (derived (name redistribution) (value none))
   =>
   (assert (recommend (measure M-MANUAL) (priority 2)
      (reason "Поток придётся пропускать через зону события — очередностью проезда управляют вручную"))))

(defrule M08-info "Высокое и критическое влияние — информировать водителей"
   (derived (name impact) (value high|critical))
   =>
   (assert (recommend (measure M-INFO) (priority 2)
      (reason "Предупреждённые водители заранее выбирают другой маршрут"))))
