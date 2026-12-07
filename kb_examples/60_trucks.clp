;;; 60_trucks.clp — пример модуля расширения базы знаний.
;;; Добавляет новую меру и два правила. Чтобы подключить модуль, скопируйте
;;; файл в kb/user/ или загрузите его на вкладке «База знаний».

(deffacts truck-measure
   (measure (id M-TRUCK) (category traffic) (title "Ограничить въезд грузовых ТС")
      (description "Временный знак 3.4 на въездах в зону влияния события")
      (norm "ГОСТ Р 52289-2019")))

(defrule X01-truck-critical "Критическое влияние на магистрали — ограничить въезд грузовых ТС"
   (derived (name impact) (value critical))
   (input (name road-category) (value magistral))
   =>
   (assert (recommend (measure M-TRUCK) (priority 2)
      (reason "Грузовые ТС медленнее разгоняются после сужения и снижают пропускную способность"))))

(defrule X02-truck-night "Ночью ограничение грузовых не вводится — в это время идёт их основной пропуск"
   (declare (salience -50))
   (input (name period) (value night))
   ?r <- (recommend (measure M-TRUCK))
   =>
   (retract ?r)
   (assert (suppressed (measure M-TRUCK) (reason "Ночью грузовой транспорт пропускается в обычном режиме"))))
